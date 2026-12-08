# frozen_string_literal: true

module Wolf3DTest
  # The game on the original's screen of 320 by 200, which a build for a computer can have (VBlank's
  # `screen :bitmap, size:`): the menus, a floor with its view and the whole status bar, the lift
  # and the screen between floors, and the screen that says you won, each laid out where the
  # original lays it. The walls are the made-up release's (Fixture::Release), and so is the art
  # unless a real copy's is handed in (Programs).
  #
  # test_menus.rb, test_status_bar.rb, test_floors.rb and test_episode_end.rb read these screens,
  # and films/original_title.rb, original_menus.rb, original_floor.rb, original_between_floors.rb
  # and original_won.rb show them.
  module OriginalScreenScene
    SIZE = [320, 200].freeze

    # How long the film holds each screen, and what is pressed on the floor: forward for a second,
    # then a turn to the right, so the view and the bar are seen moving.
    TITLE_FRAMES = 120
    FLOOR_FRAMES = 180
    WON_FRAMES = 120
    WALK_FRAMES = 60

    def self.floor_keys(frame) = frame <= WALK_FRAMES ? [:up] : [:right]

    # The lift (Programs#lift): the lever is pulled on LEVER_FRAME, the screen between floors is up
    # once the lift is in, and is held long enough to read before one press finishes its figures
    # and another leaves it. LIFT_FRAMES is a few frames after that, back on the floor.
    LEVER_FRAME = 2
    TALLY_UP = LEVER_FRAME + Wolf3D::FirstPerson::LIFT_WAIT + 4
    LEAVE_FRAMES = [TALLY_UP + 90, TALLY_UP + 92].freeze
    LIFT_FRAMES = LEAVE_FRAMES.last + 10

    # The menus (Programs#menus on the main menu, over two episodes): a press on New Game for the
    # episode list, and another on the first episode for the difficulties, each held a second.
    MENU_PRESSES = [60, 120].freeze
    MENU_FRAMES = 180

    def self.menu_keys(frame) = MENU_PRESSES.include?(frame) ? [:a] : []

    def self.lift_keys(frame) = [LEVER_FRAME, *LEAVE_FRAMES].include?(frame) ? [:a] : []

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

      # Two floors, the player standing in the first one's lift car facing its lever, with the view
      # and the whole status bar. The screen between floors is written in the menus' art. The second
      # floor has no lift, so a press that lands on it pulls nothing.
      def lift
        floors = floors_of(lift_floor("one", 4, 8), arena(name: "two", player: [9, 3]), standing: false)
        cartridge_of(floors, lettering: menu_art, bar_art: bar_art, size: SIZE)
      end

      private

      # A walled room with a lift car at +x+, +y+, where the player stands facing east at the lever.
      def lift_floor(name, x, y)
        car = { [x + 1, y] => Wolf3D::Elevator::SWITCH, [x, y] => FLOOR + 1 }
        arena(name: name, floor: FLOOR + 1, player: [x, y], cells: car)
      end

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
