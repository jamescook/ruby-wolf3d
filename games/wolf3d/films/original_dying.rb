# frozen_string_literal: true

# Dying on the original's screen of 320 by 200: the view turns to face the killer, then dots over
# to red across the original's view window, 304 by 152 at (8, 4), and nowhere round it (wolf4sdl:
# wl_game.cpp, Died). Played on the interpreter, built as test_dying.rb builds it (DyingScene),
# over a plain blue ground and a green bar:
#
#   rake film NAME=original_dying
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/dying_scene"

scene = Wolf3DTest::DyingScene
program = scene.program(size: [320, 200])
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::FRAMES],
                               keys: ->(_frame) { [] })
