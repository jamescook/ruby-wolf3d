# frozen_string_literal: true

# BJ WALKS ONTO A ONE-UP: a life, full health and twenty-five rounds, the rounds in the bar going
# from eight to thirty-three. One side, ours: the original is source, not a cartridge.
#
#   rake film NAME=one_up
require_relative "../lib/wolf3d"
require_relative "../test/support/one_up_scene"
require "stringio"

scene = Wolf3DTest::OneUpScene
rom = Wolf3D::GAME.slice(scene::CARTRIDGE_SLICE).build_rom(settings: scene::CARTRIDGE_SETTINGS, out: StringIO.new, err: StringIO.new)
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { "ours" => -> { VBlank::Diagnostics::Verifier.new(rom, frames: 0) } },
                               parts: [1..scene.run_ends],
                               keys: ->(frame) { scene.keys(frame) })
