# frozen_string_literal: true

require_relative "test_helper"

# HOW A BOSS FLOOR ENDS WHEN THERE IS NO WAY OUT, read out of A_StartDeathCam (wl_act2.cpp).
#
# THE BOSS IS BUILT TO GO DOWN TO ONE ROUND, which is a dial, because fifteen hundred hit points
# takes a chain gun most of a minute of frames with him backing away and throwing things, and what
# is being tested starts once he is down.
class TestDeathCam < Minitest::Test
  include Wolf3DTest

  Enemy = Wolf3D::Enemy
  Cam = Wolf3D::DeathCam
  Fizzle = Wolf3D::Fizzle
  Release = Wolf3D::Fixture::Release
  Behaviour = Wolf3D::Behaviour

  ROW = 12
  PLAYER_X = 3
  BOSS_X = 6

  # When the test's trigger is pulled, and the pass by which he has finished falling: five pictures,
  # the body's twenty and the 140 of his last words, at one of the original's units a pass.
  FIRED = 6
  DOWN = 235
  # ...and by which the dots have finished and the words are up.
  WORDS_UP = DOWN + Cam::HOLD + Fizzle::FRAMES + 4

  def test_the_body_lies_there_and_the_world_stops
    run = played(frames: DOWN)

    assert_equal Cam::FIRST_HOLD, run[:death_cam_stage]
    assert_equal 1, run[:death_cam_holding]
  end

  # THE VIEW FIZZLING OVER TO THE GROUND THE WORDS STAND ON, which is the FizzleFade A_StartDeathCam does
  # first, so half way through some of it is that ground and some of it is still the room.
  def test_then_the_view_dots_away
    run = played(frames: DOWN + Cam::HOLD + (Fizzle::FRAMES / 2))
    ground = (0...Fizzle::ACROSS).count { |x| run.screen.pixel(x, 20) == palette[Cam::GROUND] }

    assert_equal Cam::FIZZLING, run[:death_cam_stage]
    assert_includes (1...Fizzle::ACROSS), ground, "part of a row, not none and not all"
  end

  def test_then_the_game_says_lets_see_that_again
    run = played(frames: WORDS_UP)

    assert_equal Cam::WORDS, run[:death_cam_stage]
    assert_equal palette[Cam::GROUND], run.screen.pixel(2, 2), "the view has gone"
    refute_equal palette[Cam::GROUND], run.screen.pixel(2, Wolf3D::FirstPerson::VIEW_H), "and the bar stays"
  end

  # ON A SCREEN THAT HOLDS THE ORIGINAL'S, the ground covers all of it above the bar, frame and all
  # (FizzleFade (0, 0, screenWidth, fadeheight), fadeheight being the screen less STATUSLINES), and
  # the words go on one line, Write (0, 7, STR_SEEAGAIN): its first letter at (0, 56) and its "!" at
  # the far right (wolf4sdl: wl_act2.cpp, A_StartDeathCam).
  def test_on_a_screen_that_holds_the_original_the_words_go_on_one_line
    run = played(frames: WORDS_UP, size: [320, 200])
    art = Wolf3D::MenuArt.of(fixture.pictures)

    assert_equal Cam::WORDS, run[:death_cam_stage]
    assert_equal [palette[Cam::GROUND]], [[2, 2], [316, 2], [316, 158]].map { |x, y| run.screen.pixel(x, y) }.uniq,
                 "the ground reaches the corners above the bar"
    assert_equal art.picture(:tally_l, palette)[:data], square_on(run.screen, 0, 56, 16), "L at (0, 56)"
    # The "!" is half a letter wide, but MenuArt hands its picture over a letter wide, so only its
    # left half is read: the right half would be off the screen.
    mark = art.picture(:tally_exclamation, palette)
    assert_equal mark[:data].each_slice(mark[:width]).flat_map { |row| row.first(8) },
                 square_on(run.screen, 312, 56, 8, 16), "and ! at the right edge"
  end

  # ...and the original paints the frame round the view again before the replay (wolf4sdl:
  # wl_act2.cpp, A_StartDeathCam, DrawPlayBorder). Its dark line runs along row 3, over the window.
  def test_on_a_screen_that_holds_the_original_the_frame_is_back_for_the_replay
    run = played(frames: words_gone + 6, size: [320, 200])

    assert_equal Cam::REPLAY, run[:death_cam_stage]
    assert_equal palette[0], run.screen.pixel(160, 3), "the frame's dark line"
  end

  # THE ANGLE IS THE ORIGINAL'S FROM WHERE YOU STOOD WHEN YOU KILLED HIM, not from where you walked to.
  def test_you_are_set_down_in_front_of_him_facing_him
    run = played(frames: words_gone, walking: true)
    boss_x = run.pool(:guard, :x).compact.first

    assert_equal Cam::REPLAY, run[:death_cam_stage]
    assert_in_delta boss_x - Cam::FIRST_TRY, run[:px], 0.01, "he fell east of the spot you shot from"
    assert_equal 0, run[:view], "so you look east"
  end

  def test_a_press_cuts_the_words_short
    run = played(frames: WORDS_UP + 12) { |f| f == WORDS_UP + 6 ? [:a] : [] }

    assert_equal Cam::REPLAY, run[:death_cam_stage]
  end

  def test_he_falls_again_and_you_cannot_move
    run = played(frames: words_gone + 20) { |f| f > DOWN ? [:up] : [] }
    state = states.state_at(run.pool(:guard, :state).compact.first).name

    assert_match(/fall/, state.to_s, "he is falling again")
    assert_in_delta run.pool(:guard, :x).compact.first - Cam::FIRST_TRY, run[:px], 0.01
  end

  def test_then_the_episode_is_over
    run = played(frames: words_gone + 225 + Cam::HOLD + 4)

    assert_equal 1, run[:episode_won]
    assert_equal 1, run[:game_over]
  end

  def test_nothing_hurts_you_while_you_watch
    run = played(frames: words_gone + 40, guards: { [14, ROW] => Wolf3D::Guards::STANDING })

    assert_equal Wolf3D::FirstPerson::START_HEALTH, run[:health]
  end

  # THE GUN IS GONE AND THE WORDS DEATH CAM FLASH IN ITS PLACE (DrawPlayerWeapon, wl_draw.cpp). A
  # fixture picture is one flat colour, so its second picture is found by colour.
  def test_the_banner_shows_on_the_replay
    run = played(frames: words_gone + 48)
    ink = palette[Release::SPRITE_INK + Enemy::DEATH_CAM_PICTURE]
    lit = (0...240).count { |x| run.screen.pixel(x, Wolf3D::FirstPerson::VIEW_H / 2) == ink }

    assert_operator lit, :>, 0
  end

  def test_the_spot_you_killed_him_from_is_kept_in_a_saved_game
    assert_operator played(frames: DOWN)[:kill_x], :>, 0
  end

  def test_hans_has_no_death_cam
    %i[hans gretel mecha fake].each { |name| refute Enemy[name].ends_episode?, name }
    %i[schabbs gift fat hitler].each { |name| assert Enemy[name].ends_episode?, name }
  end

  def test_start_does_nothing_while_it_runs
    run = played(frames: DOWN + 8, menus: true) { |f| f == DOWN + 4 ? [:start] : [] }

    assert_equal Wolf3D::Menus::PLAYING, run[:menus_screen]
  end

  private

  def states = Behaviour.for(%i[schabbs])

  # The +across+ by +down+ pixels of +screen+ with their corner at +x+, +y+.
  def square_on(screen, x, y, across, down = across)
    (0...down).flat_map { |row| (0...across).map { |col| screen.pixel(x + col, y + row) } }
  end

  # How long the words stay up when nobody presses anything, and a pass to line up.
  def words_gone = WORDS_UP + Cam::WORDS_FOR

  # Stand the boss in front of the player, fire one shot at him on FIRED, and take him to one hit
  # point first so that it kills him.
  def played(frames:, walking: false, guards: {}, menus: false, size: nil, &keys)
    script = keys || ->(f) { walking && f > DOWN - 40 ? [:l] : [] }
    Reference.new.input_each_frame { |f| f == FIRED ? [:b] + script.call(f) : script.call(f) }
             .run(program(guards, menus, size), frames: frames)
  end

  def program(guards, menus, size = nil)
    @programs ||= {}
    @programs[[guards, menus, size]] ||= begin
      level = arena(side: 24, player: [PLAYER_X, ROW], things: { [BOSS_X, ROW] => Enemy[:schabbs].standing }.merge(guards))
      art = (menus || size) && Wolf3D::MenuArt.of(fixture.pictures)
      # With menus, the lettering is the menus' art, as it always is in the game (Wolf3D::GAME). A
      # screen of another size is written in it too, so its words can be read picture by picture.
      view_of(level, toughness: 1, lettering: art || nil, size: size) do |b, view, _|
        menus_on = menus && Wolf3D::Menus.new(build: b, view: view, art: art, palette: Wolf3D::Palette.game,
                                            settings: Wolf3D::Settings.new(sound: 1), starting_on: Wolf3D::Menus::PLAYING)
        game_loop { menus_on ? menus_on.update : view.update }
      end
    end
  end

  SPRITES = Enemy::ALL.flat_map(&:pictures).max + 1 + Wolf3D::WeaponAtlas::COUNT

  def fixture = @fixture ||= Release.new(set: "WL6", sprites: SPRITES, walls: (Wolf3D::Elevator::PULLED * 2) + 2)
end
