# frozen_string_literal: true

module Wolf3D
  # HOW AN EPISODE ENDS WHEN ITS BOSS HAS NO WAY OUT BEHIND HIM. Schabbs, Giftmacher, Fettgesicht and
  # Hitler fall, the game says "Let's see that again!", and the view is put down in front of the body
  # and watches him fall a second time. Then the episode is over (A_StartDeathCam, wl_act2.cpp).
  #
  # THE VIEW HAS NO CAMERA OF ITS OWN, and neither has the original's. The player IS the camera, so
  # the player is what is moved: back to where you stood when you killed him, turned to face him
  # exactly, and then set down a little way in front of him and pushed back until that is not inside
  # a wall. You are out of the game from then on, so it does not matter where that leaves you.
  #
  # THE SAME ROUTINE RUNS TWICE. The picture of the body ends the fall with this, and the second
  # fall ends with this again, which is how the original knows it has seen enough.
  #
  # WHAT THIS LEAVES OUT: the fizzle back from the words into the replay. The original dots that one
  # in as well, but it is a fizzle to a whole new picture rather than to one colour, so here the
  # picture simply changes. See Fizzle.
  class DeathCam
    game_variables kill_x: :kill_x, kill_y: :kill_y

    # Where it has got to, which the menus and the world read: the stage, whether the world stands
    # still for it, whether the words are up, the passes left in this hold, and the pass count the
    # banner flashes by.
    game_variables stage: :death_cam_stage, holding: :death_cam_holding, showing_words: :death_cam_showing_words,
                   count: :death_cam_count, blink: :death_cam_blink, saved: false
    # The boss who fell: his slot in the pool and where he lies.
    game_variables :boss, :boss_x, :boss_y, saved: false
    # #face_killer_from_spot and #place_camera_in_front (A_StartDeathCam's dx, dy, fangle and
    # dist): the line to him, then the heading along it; the best heading so far and the one being
    # tried; how far in front of him the view is set down, and whether that spot is clear of walls.
    game_variables :dx, :dy, :best, :this, :angle, :far, :done, saved: false

    # WHERE IT HAS GOT TO. Nought is that nothing is happening, and it is what the menus read.
    NOT_RUNNING = 0
    FIRST_HOLD = 1 # the body lies there a moment, with the world stopped
    FIZZLING = 2       # the view dots over to the ground the words stand on
    WORDS = 3      # "Let's see that again!"
    REPLAY = 4     # he falls again, in front of you
    LAST_HOLD = 5  # ...and lies there a moment, and the episode is over

    # The words. The original writes them on one line, Write (0, 7, STR_SEEAGAIN), which is 320
    # pixels wide and starts at row 56 (wolf4sdl: wl_act2.cpp, A_StartDeathCam; foreign.h). The
    # original's screen does the same. On any other, the words go on two lines: on a narrower one, at
    # sixteen pixels a letter, the one line would not fit.
    ONE_LINE = "LET'S SEE THAT AGAIN!"
    ONE_LINE_X = 0
    ONE_LINE_Y = 7 * 8
    FIRST_LINE = "LET'S SEE"
    SECOND_LINE = "THAT AGAIN!"
    PRINTED = Ractor.make_shareable(ONE_LINE.delete(" ").chars.uniq)

    # The ground, the same as the screen between floors, and where the two lines sit on it.
    GROUND = 0x7f
    FIRST_Y = 40
    SECOND_Y = 64

    # HOW LONG IT HOLDS, in passes. The original waits 100 of its units with the body lying there, and
    # up to 300 for the words, which a press cuts short. These run by the pass like the rest of the
    # world, so where the world runs slow they do too.
    HOLD = 100 * Enemy::SIXTHS / Enemy::SIXTHS_PER_PASS
    WORDS_FOR = 300 * Enemy::SIXTHS / Enemy::SIXTHS_PER_PASS

    # THE BANNER FLASHES on 32 units of the clock and off for 32 (GetTimeCount()&32, wl_draw.cpp).
    BANNER_FOR = 32 * Enemy::SIXTHS / Enemy::SIXTHS_PER_PASS

    # HOW FAR FROM THE BODY IT SETS YOU DOWN, and how far back each try after that (0x14000 and
    # 0x1000), and how wide a thing it wants to be clear of walls (the player's own box, PLAYERSIZE).
    FIRST_TRY = 0x14000 / Enemy::CELL.to_f
    NEXT_TRY = 0x1000 / Enemy::CELL.to_f
    BOX = 0x5800 / Enemy::CELL.to_f
    # ENOUGH TO CROSS THE WIDEST FLOOR, which is the original's "until it fits" with an end to it.
    TRIES = 64 * 16

    # +sines+ is the view's table, because the angle to the body is found by trying them. +lasting+
    # is what a saved game holds, which the spot you killed him from is part of (gamestate.killx).
    # +view+ is the view, whose frame is painted again after the words.
    def initialize(build:, player:, sines:, victory:, lettering:, lasting:, view:)
      @b = build
      @layout = ScreenLayout.of(build)
      @player = player
      @sines = sines
      @victory = victory
      @lettering = lettering
      @view = view
      @lasting = lasting
      declare
    end

    # WHAT MOVES THE BOSS AND ASKS ABOUT WALLS. Handed over after it is made, because it is told
    # about this too.
    def works_with(mind)
      @mind = mind
    end

    # How far it has got, nought when it is not running.
    attr_reader :stage

    # 1 while the whole world stands still for it, and what it is to have the words up.
    attr_reader :holding, :showing_words

    # YOU KILLED HIM FROM HERE, which has to be caught as he goes down, for he takes a while to fall
    # and you can walk about while he does (KillActor, wl_state.cpp).
    def remember_spot
      @kill_x = @player.x
      @kill_y = @player.y
    end

    # A BOSS HAS FINISHED FALLING. +guard+ is who.
    def hold_on_boss(guard)
      if @stage == NOT_RUNNING
        @boss = guard.index
        @boss_x = guard.x
        @boss_y = guard.y
        hold_for(FIRST_HOLD, HOLD)
      elsif @stage == REPLAY
        hold_for(LAST_HOLD, HOLD)
      end
    end

    # One pass while the world stands still.
    def update = @b.call(:wait_death_cam)

    # The words, painted when they go up and then left alone.
    def draw = @picture.draw

    # WHILE THE DOTS GO ON the view is not drawn, or it would paint over them. Dying's the same.
    def fizzling = @stage == FIZZLING
    def scatter_dots = @b.call(:death_cam_fizzle)

    # IS THE BANNER UP ON THIS PASS? It only is on the replay. Called once a pass, where it is drawn.
    def banner_is_up
      @blink += 1 if @stage == REPLAY
      @stage == REPLAY && ((@blink / BANNER_FOR) % 2) == 0
    end

    # A FLOOR STARTED AGAIN has no death cam running on it, whatever a game that ended left behind.
    def start_again
      @stage = NOT_RUNNING
      @holding = 0
      @showing_words = 0
    end

    private

    def declare
      b = @b
      @stage = NOT_RUNNING
      @holding = 0
      @showing_words = 0
      @count = 0
      @blink = 0

      @kill_x = 0.0
      @lasting.keep @kill_x
      @kill_y = 0.0
      @lasting.keep @kill_y

      @boss = 0
      @boss_x = 0.0
      @boss_y = 0.0

      @dx = 0.0
      @dy = 0.0
      @best = 0.0
      @this = 0.0
      @angle = 0
      @far = 0.0
      @done = 0

      @picture = b.redraw_on_change(:death_cam_words) { paint }
      @dots = Fizzle.new(build: b, colour: Palette.game[GROUND], area: :above_bar)
      b.func(:death_cam_fizzle) { @dots.scatter_dots }
      b.func(:wait_death_cam, fast: false) { wait }
      b.func(:line_up_death_cam, fast: false) { line_up }
    end

    def hold_for(stage, passes)
      @stage = stage
      @count = passes
      @holding = 1
    end

    def wait
      @count -= 1
      if @stage == WORDS
        @b.call :line_up_death_cam if @count <= 0 || @b.pressed(:any)
      elsif @stage == FIZZLING
        show_words if @dots.finished
      elsif @count <= 0
        @stage == FIRST_HOLD ? start_fizzle : @victory.won
      end
    end

    # BOTH PICTURES HOLD THE SAME ROOM by now, since the world has stood still for the whole of the
    # hold, so the two walkers are dotting over one view and it cannot shudder.
    def start_fizzle
      @dots.start_again
      @stage = FIZZLING
    end

    def show_words
      hold_for(WORDS, WORDS_FOR)
      @showing_words = 1
      @picture.changed
    end

    def paint
      @b.fill_rect 0, 0, @layout.screen_w, @layout.bar_top, Palette.game[GROUND]
      if @layout.original_screen?
        @lettering.write ONE_LINE, ONE_LINE_X, ONE_LINE_Y
      else
        @lettering.write FIRST_LINE, @lettering.centred(FIRST_LINE), FIRST_Y
        @lettering.write SECOND_LINE, @lettering.centred(SECOND_LINE), SECOND_Y
      end
    end

    # BACK TO WHERE YOU STOOD, FACING HIM, and then as near as it will go. Then he falls again.
    def line_up
      face_killer_from_spot
      place_camera_in_front
      @showing_words = 0
      @holding = 0
      @stage = REPLAY
      @mind.fall_again(@boss)
      # The words' ground covered the frame round the view, which the original paints again before
      # the replay (wolf4sdl: wl_act2.cpp, A_StartDeathCam, DrawPlayBorder). A view with no frame has none.
      @view.repaint_border if @layout.framed?
    end

    # THE ANGLE IS FOUND BY TRYING THEM ALL, once in a game: the one whose heading has the most of
    # the line to him along it. There is no arctangent here, and this is not worth carrying one for.
    def face_killer_from_spot
      @dx = @boss_x - @kill_x
      @dy = @boss_y - @kill_y
      @best = -1000.0
      @b.repeat(FirstPerson::TURN) do |a|
        @this = @dx * @sines[(a + FirstPerson::QUARTER) % FirstPerson::TURN]
        @this += @dy * @sines[a]
        if @this > @best
          @best = @this
          @angle = a
        end
      end
      @player.angle = @angle
    end

    def place_camera_in_front
      @dx = @sines[(@angle + FirstPerson::QUARTER) % FirstPerson::TURN]
      @dy = @sines[@angle]
      @far = FIRST_TRY
      @done = 0
      @b.repeat(TRIES, stop_when: @done == 1) do
        @player.x = @boss_x - (@dx * @far)
        @player.y = @boss_y - (@dy * @far)
        @done = 1
        @done = 0 if @mind.blocked_around(@player.x, @player.y, BOX)
        @far += NEXT_TRY
      end
    end
  end
end
