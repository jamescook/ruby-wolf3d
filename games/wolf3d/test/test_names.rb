# frozen_string_literal: true

require_relative "test_helper"

# A NAME HAS TO TELL A READER WHAT IT DOES OR HOLDS, without opening the body ("Naming methods" in
# .claude/CLAUDE.md). That is a judgement no test can make, so this checks only the half a pattern
# can see: the shapes that keep turning up in names that read as a story. Those shapes are an
# article, a pronoun, a vague verb with no object, a two-letter abbreviation and a whole sentence.
# VBlank holds its own lib/ to the same rules, in test/all/vblank/test_method_names.rb.
#
# It reads every name the game gives: a method, a constant, and what game code names with
# VBlank's verbs (a func, a scene, a table, a list, a pool, a variable).
class TestNames < Minitest::Test
  include Wolf3DTest

  ROOT = File.expand_path("../../..", __dir__)
  LIBS = %w[lib games/wolf3d/lib].freeze

  # `the_`, `an_` and a lone `a_` read as prose. "a frame" meaning "per frame" is a rate.
  ARTICLE = /(?:\A|_)(?:the|an)(?:_|\z)|(?:\A|_)a_(?!frame\z)/

  # A pronoun or a question word means the name is a clause of a sentence: `take_it`, `move_him`,
  # `what_am_i_standing_on`. Name the thing.
  PRONOUN = /(?:\A|_)(?:it|its|them|they|he|him|his|she|her|you|your|we|i|am|what|which|who)(?:_|\z)/

  # A verb that says something happens without saying what.
  VAGUE_VERB = /\A(?:handle|process|do|deal_with|sort_out|settle|take_care_of)_/

  # Seven words is a sentence, not a name. Six can still be a precise one.
  MOST_WORDS = 6

  # Two letters is an abbreviation unless every reader already knows it. `in?` is plain English.
  SHORT_NAMES = %w[x y w h id at of to io op ok in].freeze

  # The verbs game code names a thing with, and the name is the first symbol after them;
  # game_variables names several, so every symbol on its line is a name.
  DSL_NAME = /\b(?:func|scene|table|list|pool|var|redraw_on_change)\(?\s*:([a-z_][a-z0-9_]*)/
  VARIABLES = /\bgame_variables\b/

  Name = Data.define(:name, :where, :kind)

  private def given_names
    LIBS.flat_map { |lib| Dir.glob("#{ROOT}/#{lib}/**/*.rb").sort }.flat_map do |path|
      where = path.delete_prefix("#{ROOT}/")
      File.foreach(path).with_index(1).flat_map { |line, number| names_on(line, "#{where}:#{number}") }
    end
  end

  private def names_on(line, where)
    found = []
    method = line[/^\s*def (?:self\.)?([a-z_][a-zA-Z0-9_]*[?!=]?)/, 1]
    found << Name.new(name: method, where:, kind: :method) if method
    # A constant that holds words the player reads is named after those words (WHICH_EPISODE is
    # "Which episode to play?"), so it is let through.
    line.scan(/^\s*([A-Z][A-Z0-9_]*)\s*=(?![=~])\s*+(?!["'])/) { |(constant)| found << Name.new(name: constant.downcase, where:, kind: :constant) }
    line.scan(DSL_NAME) { |(given)| found << Name.new(name: given, where:, kind: :game) }
    if line.match?(VARIABLES)
      line.scan(/:([a-z_][a-z0-9_]*)\b(?!:)/) { |(given)| found << Name.new(name: given, where:, kind: :game) }
    end
    found
  end

  private def offenders(kinds: %i[method constant game], &rule)
    given_names.select { |given| kinds.include?(given.kind) && rule.call(given.name.delete_suffix("?").delete_suffix("!").delete_suffix("=").delete_prefix("_")) }
               .map { |given| "#{given.where}  #{given.name}" }
               .uniq
  end

  private def assert_none(found, why)
    assert_empty found, "#{why}\n#{found.join("\n")}"
  end

  def test_no_name_uses_an_article
    assert_none offenders { |name| name.match?(ARTICLE) },
                "These names use an article (the_, a_, an_). Name what it does or holds instead:"
  end

  def test_no_name_uses_a_pronoun
    assert_none offenders { |name| name.match?(PRONOUN) },
                "These names use a pronoun or a question word, so they read as a sentence. Name the thing:"
  end

  def test_no_name_starts_with_a_verb_that_says_nothing
    assert_none offenders { |name| name.match?(VAGUE_VERB) },
                "These names start with a verb that hides what happens. Say what it does:"
  end

  def test_no_name_is_a_sentence
    assert_none offenders { |name| name.split("_").size > MOST_WORDS },
                "These names are #{MOST_WORDS + 1} words or more. Name the thing, do not narrate it:"
  end

  def test_no_method_name_is_a_two_letter_abbreviation
    assert_none offenders(kinds: %i[method]) { |name| name.length <= 2 && !SHORT_NAMES.include?(name) },
                "These names are abbreviations. Spell out what they hold or do:"
  end
end
