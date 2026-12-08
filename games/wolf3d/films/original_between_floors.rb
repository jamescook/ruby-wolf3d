# frozen_string_literal: true

# The screen between floors on the original's screen of 320 by 200: the lever is pulled, the lift
# comes in, and the screen is written where LevelCompleted writes it, the floor's number from cell
# 26 (wolf4sdl: wl_inter.cpp). One press finishes the figures and another leaves, and the frame
# round the view is painted again (DrawPlayBorder). Played on the interpreter, built as
# test_floors.rb builds it (OriginalScreenScene), with this machine's copy's lettering and bar over
# the made-up release's walls:
#
#   rake film NAME=original_between_floors
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
program = scene::Programs.new(pictures: Wolf3D.vgagraph).lift
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..(scene::LIFT_FRAMES + 30)],
                               keys: ->(frame) { scene.lift_keys(frame) })
