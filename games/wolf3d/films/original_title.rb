# frozen_string_literal: true

# THE TITLE ON A SCREEN OF THE ORIGINAL'S 320 BY 200, whole and still: every column and every row
# of it, where the Advance's 240 by 160 drifts across a picture cut to 160 rows. Played on the
# interpreter, built as test_menus.rb builds it (OriginalScreenScene), with this machine's copy's
# pictures:
#
#   rake film NAME=original_title
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
program = scene::Programs.new(pictures: Wolf3D.vgagraph).menus(Wolf3D::Menus::TITLE)
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::TITLE_FRAMES],
                               keys: ->(_frame) { [] })
