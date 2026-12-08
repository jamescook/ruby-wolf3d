# frozen_string_literal: true

module Wolf3DTest
  # THE GAME ON A SCREEN OF THE ORIGINAL'S 320 BY 200, which a build for a computer can have
  # (VBlank's `screen :bitmap, size:`): the menus, a floor with its view and the whole status bar,
  # and the screen that says you won, each laid out where the original lays it. The walls are the
  # made-up release's (Fixture::Release), and so is the art unless a real copy's is handed in
  # (Programs).
  #
  # test_menus.rb, test_status_bar.rb and test_episode_end.rb read these screens, and
  # films/original_title.rb, original_floor.rb and original_won.rb show them.
  module OriginalScreenScene
    SIZE = [320, 200].freeze

    # How long the film holds each screen, and what is pressed on the floor: forward for a second,
    # then a turn to the right, so the view and the bar are seen moving.
    TITLE_FRAMES = 120
    FLOOR_FRAMES = 180
    WON_FRAMES = 120
    WALK_FRAMES = 60

    def self.floor_keys(frame) = frame <= WALK_FRAMES ? [:up] : [:right]

    # The three programs, built over one release. Kept by whoever makes one: a test keeps it per
    # Ractor, a film builds each once.
    #
    # +pictures+ is where the menus' and the bar's art comes from: the made-up release's, which a test
    # reads back, or a real copy's VGAGRAPH, which a film shows. The walls are the made-up release's
    # either way.
    class Programs
      include Field

      def initialize(pictures: nil)
        @pictures = pictures
      end

      def fixture = @fixture ||= Wolf3D::Fixture::Release.new(set: "WL6", walls: (Wolf3D::Elevator::PULLED * 2) + 2)
      def pictures = @pictures ||= fixture.pictures
      def menu_art = @menu_art ||= Wolf3D::MenuArt.of(pictures)
      def bar_art = @bar_art ||= Wolf3D::BarArt.of(pictures)

      # The menus booted on +screen+ (a Menus screen), over +episodes+ floors, one at the start of each
      # episode, so the episode list offers that many.
      def menus(screen, episodes: 1)
        level = arena
        floors = Wolf3D::Floors.new(Array.new(episodes) { |n| floor_of(level, index: n * Wolf3D::Floors::PER_EPISODE) })
        menus_over(floors, screen)
      end

      # A walled room with the view over it and the whole status bar under it.
      def floor = view_of(arena, bar_art: bar_art, lettering: menu_art, size: SIZE)

      # The screen that says you won, booted on, over a floor with a way out.
      def won = menus_over(floors_of(way_out_level), Wolf3D::Menus::WINNING)

      private

      def menus_over(floors, screen)
        art = menu_art
        cartridge_of(floors, sound: 1, lettering: art, bar_art: bar_art, size: SIZE) do |b, view, settings|
          menus = Wolf3D::Menus.new(build: b, view: view, art: art, palette: Wolf3D::Palette.game,
                                    settings: settings, starting_on: screen)
          b.game_loop { menus.update }
        end
      end
    end
  end
end
