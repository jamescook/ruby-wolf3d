# frozen_string_literal: true

require_relative "test_helper"

# Doors, which are the first thing in this game that is not scenery.
#
# A DOOR IS NOT A WALL IN ITS CELL. Its panel stands across the MIDDLE of the cell, so there is
# half a cell of open space in front of it, and a ray has to carry on past the cell's edge to
# find out whether anything is there. Everything here is about that and about what the panel
# does over time.
class TestDoors < Minitest::Test
  include Wolf3DTest

  FP = Wolf3D::FirstPerson

  def setup
    @level = fixture_level
    @doors = Wolf3D::Doors.new(@level, vswap)
  end

  # The room's own door, the one the player can reach. The other is in the outer border.
  def room_door = @doors.doors.index { |door| door.y == 36 }

  # THE GAME WITHOUT THE PICTURE, which is what everything below the drawing tests wants. These
  # ask how far a door has slid and where the player got to; not one of them reads a pixel. The
  # drawing costs about a hundred times what the game does, so running it would mean walking a
  # player across a room eighty rays at a time to look at a variable.
  def program = view_of(@level, standing: false, drawing: false)

  # Half a turn, so the player faces the door in the room's south wall.
  def about_turn = Wolf3DTest::Field.walking_turn_passes(FP::TURN / 2)

  # Turn around, walk at the door, and press the open button once on +press+ if given.
  def walk_at_the_door(frames, press: nil)
    turn = about_turn
    Reference.new.input_each_frame do |f|
      next [:left] if f <= turn
      next %i[up a] if press && f == press

      [:up]
    end.run(program, frames: frames)
  end

  # How far open a door is, as the 0-to-1 the game writes.
  def door_open(run, index) = run.list(:door_open)[index]

  def where(run) = run[:py]

  # --- what the level says ---

  def test_a_doors_panel_runs_the_way_its_code_says
    door = @doors.doors.fetch(room_door)

    # Walls to its east and west, so its panel runs east-west and a ray crossing in y meets it.
    assert_equal Wolf3D::Doors::ACROSS_Y, door.across
    assert @level.solid?(door.x - 1, door.y), "a door sits in a gap, so its sides are wall"
    assert @level.solid?(door.x + 1, door.y)
  end

  def test_a_doors_picture_is_one_of_the_last_eight_walls
    door = @doors.doors.fetch(room_door)
    first = vswap.wall_count - Wolf3D::Doors::DOOR_PICTURES

    assert_includes (first...vswap.wall_count), @doors.picture_for(door)
  end

  # --- what a door does ---

  def test_a_shut_door_will_not_let_you_through
    run = walk_at_the_door(about_turn + 80)

    assert_equal 0, door_open(run, room_door), "nothing opened it, so it is still shut"
    assert_operator where(run), :<, @doors.doors.fetch(room_door).y,
                   "the player should be stopped short of the doorway"
  end

  def test_the_button_slides_it_open_and_you_walk_through
    press = about_turn + 60
    opening = walk_at_the_door(press + 8, press: press)
    open = walk_at_the_door(press + 30, press: press)

    assert_operator door_open(opening, room_door), :>, 0, "it should be moving"
    assert_operator door_open(opening, room_door), :<, FP::DOOR_WIDE, "...but not there yet"
    assert_in_delta FP::DOOR_WIDE, door_open(open, room_door), 0.001, "and then all the way open"
    assert_operator where(open), :>, @doors.doors.fetch(room_door).y,
                   "the player should be through the doorway"
  end

  # A door only opens for someone facing it. Pressing the button with your back to one does
  # nothing, which is what stops a game opening every door in the level at once.
  def test_it_does_not_open_from_the_wrong_side_of_the_room
    run = Reference.new.input_each_frame { |f| f > 2 ? [:a] : [] }.run(program, frames: 40)

    assert_equal 0, door_open(run, room_door)
  end

  # Standing in the doorway tops the count back up, so a door cannot shut on you. Walk in and
  # stop, and it is still open long after the three seconds it would otherwise have closed in.
  def test_standing_in_the_doorway_holds_it_open
    press = about_turn + 60
    frames = press + FP::DOOR_LINGER + 90
    doorway = @doors.doors.fetch(room_door).y
    turn = about_turn

    # Walk in, then let go — otherwise the player strolls straight out the other side and the
    # test is about something else entirely.
    stop = press + 26
    run = Reference.new.input_each_frame do |f|
      next [:left] if f <= turn
      next %i[up a] if f == press
      next [] if f > stop

      [:up]
    end.run(program, frames: frames)

    # Only meaningful if the player really did stop in the doorway rather than walking on.
    assert_equal doorway, where(run).floor, "the player should have come to rest in the doorway"
    assert_in_delta FP::DOOR_WIDE, door_open(run, room_door), 0.001,
                    "a door cannot shut on somebody standing in it"
  end

  # A MAN IN THE DOORWAY HOLDS IT OPEN TOO, which is the original's CloseDoor (wl_act1.cpp): a door
  # whose time is up does not start to shut while anybody is in its cell. Nothing in the game
  # holds a guard still once he has seen you, and he sees anybody close enough to open a door, so
  # the corridor holds him: he stands in the doorway with the player in the one cell on his west
  # and a locked door on his east, and has nowhere to go. Long after its time the door is still
  # wide. With nobody in it the same door has shut.
  DOORWAY = [7, 8].freeze
  LOCKED_BEYOND = [8, 8].freeze

  def corridor_with_doorway(guards)
    map = Array.new(SIDE * SIDE, WALL)
    (2..6).each { |x| map[(8 * SIDE) + x] = FLOOR }
    map[(8 * SIDE) + DOORWAY.first] = Wolf3D::Level::DOORS.first
    map[(8 * SIDE) + LOCKED_BEYOND.first] = Wolf3D::Level::LOCKED_DOORS.first
    (9..10).each { |x| map[(8 * SIDE) + x] = FLOOR }
    level_of(map, SIDE, player: [6, 8], guards: guards)
  end

  def guard_in_doorway_run(guards)
    press = 5
    Reference.new.input_each_frame { |f| f == press ? [:a] : [] }
             .run(view_of(corridor_with_doorway(guards), drawing: false),
                  frames: press + FP::DOOR_LINGER + 120)
  end

  def test_a_man_in_the_doorway_holds_it_open
    run = guard_in_doorway_run([[*DOORWAY, :east]])

    assert_equal DOORWAY.first, run.pool(:guard, :x).first.to_i, "the guard is still in the doorway"
    assert_in_delta FP::DOOR_WIDE, door_open(run, 0), 0.001, "a door does not shut on a man in it"
  end

  def test_with_nobody_in_the_doorway_it_shuts
    run = guard_in_doorway_run([])

    assert_in_delta 0.0, door_open(run, 0), 0.001, "nobody in the way, so it has shut"
  end

  # --- keys ---

  def test_a_locked_door_stays_shut_without_its_key
    locked = @doors.doors.index { |door| door.lock == :gold }

    refute_nil locked, "the fixture floor should have a gold-locked door"

    # Turn left a quarter to face the room's west wall, then walk into it and press.
    quarter = Wolf3DTest::Field.walking_turn_passes(FP::TURN / 4)
    run = Reference.new.input_each_frame do |f|
      next [:left] if f <= quarter
      next %i[up a] if f > quarter + 40

      [:up]
    end.run(program, frames: quarter + 80)

    assert_equal 0, run[:keys], "nothing was picked up"
    assert_equal 0, door_open(run, locked), "and so the locked door did not move"
  end

  # The key lies one cell north of where the player starts, which is the way they already face.
  def test_walking_over_a_key_picks_it_up_and_then_the_locked_door_opens
    locked = @doors.doors.index { |door| door.lock == :gold }
    quarter = Wolf3DTest::Field.walking_turn_passes(FP::TURN / 4)

    got = Reference.new.hold(:up).run(program, frames: 20)

    assert_equal Wolf3D::FirstPerson::KEY_BITS[:gold], got[:keys], "the key should be in hand"

    # ...now go and use it. The locked door is in the west wall on the row the player STARTS
    # on, so this walks north over the key, back south to that row, then turns west.
    north = 20
    back = north + 20
    turned = back + quarter
    run = Reference.new.input_each_frame do |f|
      next [:up] if f <= north
      next [:down] if f <= back
      next [:left] if f <= turned
      next %i[up a] if f > turned + 40

      [:up]
    end.run(program, frames: turned + 90)

    assert_equal Wolf3D::FirstPerson::KEY_BITS[:gold], run[:keys], "still carrying it"
    assert_operator door_open(run, locked), :>, 0, "with the key, the locked door opens"
  end

  # ON THE CONSOLE. Everything above reads the interpreter, which says what the program MEANS.
  # This says the cartridge does it too: the same walk, once leaning on the button and once
  # not. Shut, the door stops the player short of it; opened, they walk through.
  #
  # IT WALKS DUE EAST, ALONG A CORRIDOR MADE FOR IT, and that is not decoration. A frame is not
  # the same thing to the two backends — the interpreter runs the game loop once per frame it
  # is asked for, the console once per frame it has TIME for — so a console test can only count
  # display frames and hope they buy the game passes it wanted. This one used to turn the player
  # round first, and a turn cannot land exactly: the view moves six angle units a pass and a
  # half turn is not a multiple of six, so the player walked a few degrees off south. A few
  # degrees off for fifty passes drifts them half a cell sideways, and this game lets you slide
  # along what you cannot walk through — so they slid out of the doorway while the door was
  # still opening, and whether they made it came down to about three passes either way. Any
  # change anywhere that shifted the pass rate flipped it.
  #
  # Due east has no such problem: the sideways step is exactly zero, so the player stands in the
  # doorway however long the door takes and however fast the cartridge happens to run.
  DOOR_AT = 12        # a small field with a wall across it here, and a door in that wall
  START_AT = 8
  CONSOLE_FRAMES = 300

  # A corridor running east with a door across it. The even door code is the panel that runs
  # north-south, which is the one you walk through going east.
  def corridor(start: START_AT)
    arena(player: [start, START_AT], walls: (0...SIDE).map { |y| [DOOR_AT, y] },
          cells: { [DOOR_AT, START_AT] => Wolf3D::Level::DOORS.first })
  end

  def corridor_program(level) = view_of(level, standing: false)

  # A DOOR IS SOMETHING YOU SEE, not only something you walk through, and the ray that meets one
  # does the most delicate thing in this renderer. A panel stands across the MIDDLE of its cell,
  # so the ray cannot stop where the cell begins: it carries half a cell further and asks what
  # is there. Shut, the panel is what you see, and it is close. Open, the ray goes through and
  # meets the far end of the corridor — further away, and so standing shorter on the screen.
  #
  # This is the only test that looks at a door. The rest read how far one has slid, which is a
  # different question and a hundred times cheaper to ask.
  def test_a_shut_door_is_seen_and_an_open_one_is_seen_through
    beside_it = corridor_program(corridor(start: DOOR_AT - 1))
    shut = Reference.new.run(beside_it, frames: 3)
    opened = Reference.new.input_each_frame { |f| f == 2 ? [:a] : [] }.run(beside_it, frames: 40)

    assert_equal 0, wall_top(shut), "shut, the panel is right in front of you and fills the view"
    assert_operator wall_top(opened), :>, 20,
                    "open, the ray goes through and the far end of the corridor stands shorter"
  end

  # How far down the screen the wall ahead starts, at the middle of the view.
  def wall_top(run)
    (0...FP::HORIZON).find { |y| run.screen.pixel(120, y) != FP::CEILING } || FP::HORIZON
  end

  def test_the_console_opens_the_door_too
    keys = Constants
    walking = ->(_f) { keys::KEY_UP }
    # Tapped rather than held, since only the moment of pressing counts.
    opening = ->(f) { keys::KEY_UP | ((f / 6).even? ? keys::KEY_A : 0) }

    # The build record goes in with the code, so the emulator reads `px` back in cells.
    backend = GBA.new
    program = corridor_program(corridor)
    rom = ROM.assemble(backend.lower(program), title: "DOORS", built: backend.build_record(program))
    stopped = Verifier.new(rom, frames: CONSOLE_FRAMES, keys: walking)
    through = Verifier.new(rom, frames: CONSOLE_FRAMES, keys: opening)

    refute stopped.frame_gba.all?(&:zero?), "the cartridge should be drawing something"
    assert_operator stopped.var(:px), :<, DOOR_AT,
                    "with nothing pressed, the shut door stops the player short of it"
    assert_operator through.var(:px), :>, DOOR_AT,
                    "with the button, the console opens it and the player walks through"
  end
end
