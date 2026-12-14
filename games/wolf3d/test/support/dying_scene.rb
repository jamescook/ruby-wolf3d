# frozen_string_literal: true

module Wolf3DTest
  # Dying, driven straight: a player facing east, a killer standing north of them, and the view
  # turning to face him and then dotting over to red (Wolf3D::Dying). It runs over a plain
  # background where a red pixel means one thing, and a bar of one colour under the view.
  #
  # test_dying.rb reads it on the Advance's screen and on the original's 320 by 200, and
  # films/original_dying.rb shows the original's.
  module DyingScene
    # Long enough for the worst turn there can be, the settle, and the whole fizzle.
    FRAMES = Wolf3D::Dying::MOST_TURNS + Wolf3D::Dying::SETTLE + Wolf3D::Fizzle::FRAMES + 8

    RED = Wolf3D::Palette.game[Wolf3D::Dying::INK]
    GROUND = VBlank::Graphics::Color.resolve(:blue)
    BAR = VBlank::Graphics::Color.resolve(:green)

    # A killer standing at +kill_x+, +kill_y+, north of a player at (8.5, 8.5) who is facing east,
    # so the turn has a quarter of a circle to cover and a side to pick. +size+ is a screen of
    # another size than the Advance's, which builds for a computer.
    #
    # +saving+ hands what a saved game keeps of it (whether you are dying, and which way the eye
    # looks) to a save record, and puts the death on buttons: A saves, B loads and L strikes. A load
    # paints the background again, which is the picture a loaded game would draw.
    def self.program(kill_x: 8.5, kill_y: 4.5, tear_free: true, saving: false, size: nil)
      VBlank.game("DYING", consoles: %i[gba]) do
        screen :bitmap, tear_free: tear_free, size: size
        layout = Wolf3D::ScreenLayout.of(self)
        lasting = Wolf3D::LastingState.new(build: self)
        sin = table :sin, (0...Wolf3D::FirstPerson::TURN).map { |a| Math.sin(a * 2 * Math::PI / Wolf3D::FirstPerson::TURN) }
        player = Wolf3D::Player.declare(build: self, lasting: lasting, x: 8.5, y: 8.5, angle: 0)
        killer = Struct.new(:x, :y).new(var(:kx, kill_x), var(:ky, kill_y))
        settling = var :settling, 0

        dying = Wolf3D::Dying.new(build: self, player: player, sines: sin, lasting: lasting)
        record = save_data(:game, copies: 1)
        lasting.keep_in(record)
        game = saving && record

        once_a_frame { dying.turn }
        game_loop do
          # Both pages want the background before anything is added to it, and a frame paints one
          # of them, so it goes on twice, and only then is the player struck.
          if settling < 2
            clear_screen GROUND
            fill_rect 0, layout.bar_top, layout.screen_w, layout.bar_h, BAR
            settling += 1
          elsif !game
            dying.struck_by(killer)
          end
          if game
            game[0].save if pressed(:a)
            if pressed(:b)
              game[0].load
              settling = 0
            end
            dying.struck_by(killer) if pressed(:l)
          end
          dying.draw
        end
      end.program(for_computer: !size.nil?)
    end
  end
end
