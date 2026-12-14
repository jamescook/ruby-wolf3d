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

    # The lift (Programs#lift). The player starts on the cell before the lift's door, facing it: a
    # press on OPEN_FRAME opens the door, and forward through WALK_IN, a step a frame, walks through
    # it to the middle of the car, the lever a cell ahead. The lever is pulled on LEVER_FRAME. The
    # screen between floors is up once the lift is in, and is held long enough to read before one
    # press finishes its figures and another leaves it. LIFT_FRAMES is a few frames after that, on
    # the next floor, and PLAYED_FRAMES a few seconds of play there: forward, a turn to the right,
    # and forward again.
    OPEN_FRAME = 20
    WALK_IN = 50..73
    LEVER_FRAME = 100
    TALLY_UP = LEVER_FRAME + Wolf3D::FirstPerson::LIFT_WAIT + 4
    LEAVE_FRAMES = [TALLY_UP + 90, TALLY_UP + 92].freeze
    LIFT_FRAMES = LEAVE_FRAMES.last + 10
    PLAYED_FRAMES = LIFT_FRAMES + 150

    def self.lift_keys(frame)
      return [:a] if [OPEN_FRAME, LEVER_FRAME, *LEAVE_FRAMES].include?(frame)
      return [:up] if WALK_IN.cover?(frame)
      return [] if frame <= LIFT_FRAMES
      return [:up] if frame <= LIFT_FRAMES + 45
      return [:right] if frame <= LIFT_FRAMES + 65

      [:up]
    end

    # The menus (Programs#menus on the main menu, over two episodes): a press on New Game for the
    # episode list, and another on the first episode for the difficulties, each held a second.
    MENU_PRESSES = [60, 120].freeze
    MENU_FRAMES = 180

    def self.menu_keys(frame) = MENU_PRESSES.include?(frame) ? [:a] : []

    # The programs, built over one release. Kept by whoever makes one: a test keeps it per Ractor, a
    # film builds each once.
    #
    # +pictures+ is where the menus' and the bar's art comes from: the made-up release's, which a test
    # reads back, or a real copy's VGAGRAPH, which a film shows. +real+ takes the art, the walls and
    # the lift's two floors from this machine's copy as well (Wolf3D.vgagraph, .vswap and .maps), so
    # a film shows the game; the tests leave it off and play the made-up release.
    class Programs
      include Field

      def initialize(pictures: nil, real: false)
        @real = real
        @pictures = pictures || (Wolf3D.vgagraph if real)
      end

      def fixture = @fixture ||= Wolf3D::Fixture::Release.new(set: "WL6", walls: (Wolf3D::Elevator::PULLED * 2) + 2)
      def vswap = @vswap ||= @real ? Wolf3D.vswap : super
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

      # Two floors with the view and the whole status bar, the player starting one cell back from
      # the first one's lift, facing its door (lift_keys). The screen between floors is written in the
      # menus' art. On the made-up release the first floor is a room with a door, a car and a lever
      # laid out as the real first floor's are, and the second is an empty room; with +real+ they
      # are the first two floors of this machine's copy, with everything that stands on them, and the
      # pistol in your hands. +size+ nil is the Advance's screen.
      def lift(size: SIZE)
        floors = @real ? real_lift_floors : floors_of(lift_floor, arena(name: "two", player: [9, 3]), standing: false)
        gun = Wolf3D::WeaponAtlas.new(vswap, palette) if @real
        cartridge_of(floors, lettering: menu_art, bar_art: bar_art, gun_art: gun, size: size)
      end

      private

      # The made-up first floor: from the player east, a door, the car and the lever, with wall above
      # and below the door and the car so it is a lift and not a doorway in the open.
      def lift_floor(x = 4, y = 8)
        cells = { [x + 1, y] => Wolf3D::Level::ELEVATOR_DOORS.first, [x + 2, y] => FLOOR + 1,
                  [x + 3, y] => Wolf3D::Elevator::SWITCH }
        walls = [x + 1, x + 2].flat_map { |at| [[at, y - 1], [at, y + 1]] }
        arena(name: "one", floor: FLOOR + 1, player: [x, y], walls: walls, cells: cells)
      end

      # The copy's first two floors, the first started where lift_floor starts the made-up one: on
      # the cell west of the door of the lift that goes on to the next floor, facing east.
      def real_lift_floors
        first, second = Wolf3D.maps[0], Wolf3D.maps[1]
        lift = Wolf3D::Elevator.new(first)
        lever = lift.levers.find do |at|
          first.door?(at.x - 2, at.y) && first.wall_code(at.x - 1, at.y) != Wolf3D::Elevator::SECRET_CAR
        end
        floors_of(first.starting_at(lever.x - 3, lever.y, facing: :east), second)
      end

      def menus_over(floors, screen)
        art = menu_art
        cartridge_of(floors, sound: 1, lettering: art, bar_art: bar_art, size: SIZE, saved: false) do |b, view, settings|
          menus = Wolf3D::Menus.new(build: b, view: view, art: art, palette: Wolf3D::Palette.game,
                                    settings: settings, starting_on: screen)
          b.game_loop { menus.update }
        end
      end
    end
  end
end
