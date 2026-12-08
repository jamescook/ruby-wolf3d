# frozen_string_literal: true

# The lift and the screen between floors on the original's screen of 320 by 200, on this machine's
# copy: its first floor, from the cell before the lift's door. The door opens, you walk into the car
# and pull the lever, and the screen is written where LevelCompleted writes it, the floor's number
# from cell 26 (wolf4sdl: wl_inter.cpp). One press finishes the figures and another leaves, the
# frame round the view is painted again (DrawPlayBorder), and the second floor plays from its start
# for a few seconds, walking and turning. Played on the interpreter, built as test_floors.rb builds
# it (OriginalScreenScene), which plays the same steps on the made-up release:
#
#   rake film NAME=original_between_floors
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
program = scene::Programs.new(real: true).lift
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::PLAYED_FRAMES],
                               keys: ->(frame) { scene.lift_keys(frame) })
