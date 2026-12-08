# frozen_string_literal: true

# The screen that says you won, on the original's screen of 320 by 200: its layout whole and still
# (wolf4sdl: wl_inter.cpp, Victory), where the Advance's 240 by 160 drifts across it. Played on the
# interpreter, built as test_episode_end.rb builds it (OriginalScreenScene), with this machine's
# copy's pictures:
#
#   rake film NAME=original_won
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
program = scene::Programs.new(pictures: Wolf3D.vgagraph).won
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::WON_FRAMES],
                               keys: ->(_frame) { [] })
