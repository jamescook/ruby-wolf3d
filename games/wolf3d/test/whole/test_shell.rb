# frozen_string_literal: true

require_relative "../test_helper"
require "vblank/live"

# THE GAME WITH NONE OF THE ORIGINAL IN IT PLAYS AS THE SAME GAME BUILT FROM YOUR COPY, held before
# every commit as `rake shell:check` holds it by hand (VBlank::Live::ShellCheck, the same check for
# every port). The shell is built with no copy in reach, so a part of the game that reads the copy in
# Ruby stops it here. Its first start is handed the copy wolf3d.yml names and unpacks it; the pack it
# keeps must be the all-in-one build's, byte for byte; its second start plays from that pack with the
# copy gone. Both starts and the all-in-one build then play the Rakefile's tape, and every picture
# and every sample of sound must match. The check raises naming the first step that differs.
#
# It holds only what the tape reaches: the menus, the first floor and a fight with its guards. A
# change a player sees past that lengthens the tape, from power-on.
class TestShell < Minitest::Test
  include Wolf3DTest

  whole_game

  # The presses `rake shell:check` plays (the Rakefile says how it was recorded).
  TAPE_FILE = File.expand_path("../../shell-check--shareware-floor-1.tape", __dir__)

  def test_shell_plays_as_all_in_one_build
    said = []
    check = VBlank::Live::ShellCheck.new(whole_game, tape: VBlank::Playthroughs::Tape.read(TAPE_FILE),
                                                       say: ->(line) { said << line })
    check.run

    assert_equal "The shell of #{whole_game.title} plays as its all-in-one build does", said.last
  end
end
