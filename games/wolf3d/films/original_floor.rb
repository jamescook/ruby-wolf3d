# frozen_string_literal: true

# A FLOOR ON A SCREEN OF THE ORIGINAL'S 320 BY 200: the view in the original's window, framed as
# DrawPlayBorder frames it, with the original's field of view, and the whole status bar plate under
# it with each field where the original draws it. A walk forward, then a turn. Played on the
# interpreter, built as test_status_bar.rb builds it (OriginalScreenScene), with this machine's
# copy's bar and lettering over the made-up release's walls:
#
#   rake film NAME=original_floor
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
program = scene::Programs.new(pictures: Wolf3D.vgagraph).floor
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::FLOOR_FRAMES],
                               keys: ->(frame) { scene.floor_keys(frame) })
