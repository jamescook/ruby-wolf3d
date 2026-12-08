# frozen_string_literal: true

# The menus on the original's screen of 320 by 200, each list where its CP_iteminfo puts it
# (wolf4sdl: wl_menu.cpp, with the places from wl_menu.h): the main menu under its plate, then a
# press on New Game for the episode list, and another for the difficulties beside their portrait.
# Played on the interpreter, built as test_menus.rb builds it (OriginalScreenScene), with this
# machine's copy's pictures:
#
#   rake film NAME=original_menus
require_relative "../lib/wolf3d"
# After the game, as the test setup does: past this line a block may name the tests' own helpers.
require "vblank/testing"
require_relative "../test/support/field"
require_relative "../test/support/original_screen_scene"

scene = Wolf3DTest::OriginalScreenScene
program = scene::Programs.new(pictures: Wolf3D.vgagraph).menus(Wolf3D::Menus::MENU, episodes: 2)
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "320 by 200" => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::MENU_FRAMES],
                               keys: ->(frame) { scene.menu_keys(frame) })
