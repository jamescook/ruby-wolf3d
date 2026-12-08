# frozen_string_literal: true

require_relative "test_helper"

# Wolfenstein's AdLib effect driver (id_sd.cpp, SDL_ALPlaySound and SDL_ALService): a byte of pitch
# every 1/140 of a second in the effect's one block, nought for a rest. What the chip does with a
# pitch, an envelope or a modulator is VBlank's OPL2, tested there.
class TestAdlibEffectPlayer < Minitest::Test
  include Wolf3DTest

  Player = Wolf3D::AdlibEffectPlayer
  AdLib = Wolf3D::AdlibSounds

  # Multiple 1, the sustaining envelope, attack at once, no decay. Level 63 is as quiet as an
  # operator goes, which leaves the carrier alone.
  HOLDING = { char: 0x21, scale: 0, attack: 0xf0, sustain: 0x00, wave: 0 }.freeze
  SILENT_MODULATOR = HOLDING.merge(scale: 0x3f).freeze

  def instrument(modulator: SILENT_MODULATOR, carrier: HOLDING)
    AdLib::Instrument.new(modulator: AdLib::Operator.new(**modulator), carrier: AdLib::Operator.new(**carrier))
  end

  def effect(notes, block: 4, **) = AdLib::Effect.new(priority: 1, instrument: instrument(**), block: block, notes: notes)

  def rising_crossings(samples) = samples.each_cons(2).count { |a, b| a.negative? && !b.negative? }

  def loudness(samples) = samples.map(&:abs).max

  # A note's byte is the low part of the pitch, and the effect's block its octave:
  # F = fnum * 49716 * 2^(block - 20).
  def test_pitch_comes_from_the_note_and_the_block
    samples = Player.render(effect([200] * 70, block: 5))
    heard = rising_crossings(samples.first(Player::RENDER_RATE / 2)) * 2

    assert_in_delta 200 * 49_716 * (2.0**-15), heard, 6
  end

  def test_a_nought_is_a_rest
    samples = Player.render(effect(([200] * 14) + ([0] * 28) + ([200] * 14), carrier: HOLDING.merge(sustain: 0x0f)))
    middle = samples[(Player::RENDER_RATE * 0.2).to_i, 200]

    assert_operator loudness(samples), :>, 60
    assert_operator loudness(middle), :<, 8, "the fastest release has finished by then"
  end

  def test_a_rest_before_the_first_note_is_silence_and_then_the_note
    samples = Player.render(effect(([0] * 7) + ([200] * 14)))

    assert_operator samples.length, :>, 1000
    assert_equal 0, loudness(samples.first(300))
  end

  def test_a_render_is_signed_bytes_and_stops_when_the_sound_does
    samples = Player.render(effect([200] * 14))

    assert(samples.all? { |sample| sample.between?(-128, 127) })
    assert_operator samples.length, :<, Player::RENDER_RATE, "no silent tail"
  end

  def test_the_same_effect_renders_the_same
    assert_equal Player.render(effect([200] * 14)), Player.render(effect([200] * 14))
  end
end
