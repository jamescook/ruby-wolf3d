# frozen_string_literal: true

# Which of a wall's two pictures shows, on this machine's copy, on the Advance's screen beside the
# original's 320 by 200. A wall seen looking east or west wears its second, darker picture, and one
# seen looking north or south its first (wolf4sdl: wl_draw.cpp, HitVertWall and HitHorizWall). So
# down the first floor's corridor to its lift the walls either side are the lighter and the lift's
# door and the lever panel ahead the darker; in the car the lever is the panel with its handle up,
# and pulled, the handle down. Then the second floor, walking and turning, its walls changing shade
# as they turn. Played on the interpreter, built as test_floors.rb builds the lift
# (OriginalScreenScene):
#
#   rake film NAME=wall_faces
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
programs = scene::Programs.new(real: true)
advance = programs.lift(size: nil)
original = programs.lift
interpreter = ->(program) { -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } }
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "Advance" => interpreter.call(advance), "320 by 200" => interpreter.call(original) },
                               parts: [1..scene::TALLY_UP, scene::LIFT_FRAMES..scene::PLAYED_FRAMES],
                               keys: ->(frame) { scene.lift_keys(frame) })
