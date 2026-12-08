# frozen_string_literal: true

# The death cam on the original's screen of 320 by 200: the boss falls, the whole screen above the
# bar dots over to the ground, "LET'S SEE THAT AGAIN!" goes up on one line at row 56, and then the
# frame round the view comes back for the replay (wolf4sdl: wl_act2.cpp, A_StartDeathCam). Played
# on the interpreter, built as test_death_cam.rb builds it (DeathCamScene), with this machine's
# copy's lettering over the made-up release's walls and sprites:
#
#   rake film NAME=original_death_cam
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/death_cam_scene"

scene = Wolf3DTest::DeathCamScene
program = scene::Programs.new(pictures: Wolf3D.vgagraph).program(size: [320, 200])
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [(scene::DOWN - 30)..(scene::WORDS_GONE + 60)],
                               keys: ->(frame) { scene.keys(frame) })
