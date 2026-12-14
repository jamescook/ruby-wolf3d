# frozen_string_literal: true

module Wolf3DTest
  # A boss floor with no way out, ended by the death cam (wolf4sdl: wl_act2.cpp, A_StartDeathCam).
  # Schabbs stands three cells in front of the player, built to go down to one round, and one shot
  # on FIRED kills him. He falls, the view dots over to the ground the words stand on, the words go
  # up, and he falls again in front of you.
  #
  # The boss is built to go down to one round, which is a dial, because fifteen hundred hit points
  # takes a chain gun most of a minute of frames with him backing away and throwing things, and what
  # is tested starts once he is down.
  #
  # test_death_cam.rb reads it, and films/original_death_cam.rb shows it on the original's screen.
  module DeathCamScene
    ROW = 12
    PLAYER_X = 3
    BOSS_X = 6

    # When the trigger is pulled, and the pass by which he has finished falling: five pictures, the
    # body's twenty and the 140 of his last words, at one of the original's units a pass.
    FIRED = 6
    DOWN = 235
    # ...by which the dots have finished and the words are up...
    WORDS_UP = DOWN + Wolf3D::DeathCam::HOLD + Wolf3D::Fizzle::FRAMES + 4
    # ...and by which they have gone again with nobody pressing anything, and a pass to line up.
    WORDS_GONE = WORDS_UP + Wolf3D::DeathCam::WORDS_FOR

    def self.keys(frame) = frame == FIRED ? [:b] : []

    SPRITES = Wolf3D::Enemy::ALL.flat_map(&:pictures).max + 1 + Wolf3D::WeaponAtlas::COUNT

    # The programs, built over one release and kept by whoever makes them.
    #
    # +pictures+ is where the lettering comes from: the made-up release's, which a test reads back,
    # or a real copy's VGAGRAPH, which a film shows. The walls and sprites are the made-up release's
    # either way.
    class Programs
      include Field

      def initialize(pictures: nil)
        @pictures = pictures
      end

      def fixture
        @fixture ||= Wolf3D::Fixture::Release.new(set: "WL6", sprites: SPRITES,
                                                  walls: (Wolf3D::Elevator::PULLED * 2) + 2)
      end

      def pictures = @pictures ||= fixture.pictures

      # The floor, with +guards+ standing too (cell to code). +menus+ runs the menus over it; +size+
      # is a screen of another size than the Advance's.
      def program(guards: {}, menus: false, size: nil)
        level = arena(side: 24, player: [PLAYER_X, ROW],
                      things: { [BOSS_X, ROW] => Wolf3D::Enemy[:schabbs].standing }.merge(guards))
        art = (menus || size) && Wolf3D::MenuArt.of(pictures)
        # With menus, the lettering is the menus' art, as it always is in the game (Wolf3D::GAME). A
        # screen of another size is written in it too, so its words can be read picture by picture, and
        # its bar is the plate.
        bar = size && Wolf3D::BarArt.of(pictures)
        view_of(level, toughness: 1, lettering: art || nil, bar_art: bar || nil, size: size, saved: !menus) do |b, view, _|
          menus_on = menus && Wolf3D::Menus.new(build: b, view: view, art: art, palette: Wolf3D::Palette.game,
                                              settings: Wolf3D::Settings.new(sound: 1),
                                              starting_on: Wolf3D::Menus::PLAYING)
          game_loop { menus_on ? menus_on.update : view.update }
        end
      end
    end
  end
end
