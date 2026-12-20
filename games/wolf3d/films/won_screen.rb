# frozen_string_literal: true

# A whole build's screen that says you won, laid out where the original lays it (wl_inter.cpp,
# Victory) and drifting over that layout: a wait at the top-left, the walk to the bottom-right, a
# wait there and the walk home. The copy is the one this machine names, so the film is made once
# for each:
#
#   rake film NAME=won_screen
#   WOLF3D_COPY=shareware rake film NAME=won_screen
require_relative "../lib/wolf3d"
require_relative "../test/support/won_scene"
require "stringio"

scene = Wolf3DTest::WonScene
program = Wolf3D::GAME.slice(scene::SLICE).checked_program(err: StringIO.new, settings: scene::SETTINGS)
VBlank::Diagnostics::Film.make(ARGV.fetch(0),
                               sides: { Wolf3D.data.label => -> { VBlank::Playthroughs::LoweredGame.new(program, "interpreter") } },
                               parts: [1..scene::CYCLE_FRAMES],
                               keys: ->(frame) { scene.keys(frame) })
