# frozen_string_literal: true

require_relative "pilot/sight"
require_relative "pilot/walker"
require_relative "pilot/supplies"
require_relative "pilot/gunfight"
require_relative "pilot/ambush"
require_relative "pilot/standoff"
require_relative "pilot/floor_plan"
require_relative "pilot/boss_fight"
require_relative "pilot/secret_plan"
require_relative "pilot/strategy"
require_relative "pilot/floor_play"
require_relative "pilot/run_log"

module Wolf3D
  # A PLAYER MADE OF RUBY: asked before each frame what to press, it reads the running game and
  # answers a list of buttons. tools/play_shareware.rb hands it to a playthrough, and every frame
  # goes on the tape, so the tape plays back with none of this present.
  #
  # IT KNOWS THE MAPS AND READS THE REST. FloorReport says how a floor can be finished, and the
  # running game says where the player is and who is alive. Everything is worked out again as it
  # plays, because a guard does what the random numbers say and no list of presses could answer him.
  #
  # IT PLAYS AS A PERSON WOULD, on the easiest setting or the hardest: walk the way out, open the
  # secret wall that hides a better gun, shoot whoever is in sight, fetch what is near and needed. It
  # presses buttons and nothing else, so what it finishes a person can finish.
  #
  # IT TAKES A PERSON'S TIME TO REACT. It has every man's place to the pixel, so left to itself it
  # shoots through the first crack of a door. So it looks through a door only when the door is right
  # open, it walks on for a moment after a man comes into sight, and it fires at once only when he is
  # on top of it or has just hurt it.
  #
  # This class is the menus and the count of passes. Each floor, and each life on it, is a FloorPlay,
  # and what that holds is in pilot/.
  class Pilot
    # The game is over and there is nothing left to steer.
    class Lost < StandardError; end

    # On the menus, frames between two presses of a button read on its edge, and how many it stays
    # down.
    MENU_PRESS_EVERY_FRAMES = 24
    PRESS_FRAMES = 2

    # IT DECIDES ONCE A PASS, because a pass is what the world moves by, and a pass takes two or three
    # frames on a cartridge and one anywhere else. Counted in passes, what it does is the same on every
    # way of running. The running game counts the passes it has finished (its +passes+).

    # The original's four settings, top row first (gd_baby and the rest, in wl_def.h).
    DIFFICULTY_NAMES = %w[baby easy medium hard].freeze
    HARDEST_DIFFICULTY = DIFFICULTY_NAMES.length - 1

    # The difficulty screen starts on its top row, and each row down is one press. That screen and
    # the one for a name fade in first, and they read a press on a pass that can take a few frames,
    # so each press is held and spaced.
    SCREEN_SETTLE_FRAMES = 40
    HELD_PRESS_FRAMES = 4
    HELD_PRESS_SPACING_FRAMES = 24

    # How long a person stays on each screen after the win. It is long enough to read a page.
    ENDING_SCREEN_FRAMES = 600

    # WHAT IT PUTS ON THE TABLE. On a pad up walks the alphabet from a blank and right moves to the
    # next letter (HighScores), so a name is a list of presses, and A finishes it.
    TABLE_NAME = "BJ"
    NAME_PRESSES = (TABLE_NAME.chars.flat_map { |letter| ([:up] * HighScores::ALPHABET.index(letter)) + [:right] } + [:a]).freeze

    # +maps+ are the floors of the copy, in the order they are played. +first_floor+ is the place in
    # them of the cartridge's first floor, for a cartridge built to start later (WOLF3D_FROM): the game
    # counts its floors from the one it starts on. +difficulty+ is the row of the difficulty screen,
    # counted from nought. +log+ is told each floor that starts and each death. +run_log+, a RunLog, is
    # told everything that happens in play. +one_life+ ends the run at the first death, for trying one
    # floor over and over.
    def initialize(maps, difficulty: 0, log: $stderr, run_log: nil, first_floor: 0, one_life: false)
      @difficulty = difficulty
      @log = log
      @run_log = run_log
      @one_life = one_life
      @first_floor = first_floor
      @levels = (first_floor...maps.count).map { |n| maps[n] }
      @reports = @levels.map { |level| FloorReport.new(level) }
      @scenery = @levels.map { |level| Scenery.new(level) }
      @frame = 0
      @pass = 0
      @passes_seen = nil
      @buttons = []
      @difficulty_frames = 0
      @name_frames = 0
      @reading_frames = 0
    end

    # What to hold for the next frame, or :done on the screen that says you won.
    def buttons_for(game)
      @frame += 1
      screen = game.var(:menus_screen)
      return finish_run(won: true) if screen == Menus::WINNING
      return menu_buttons(screen) unless screen == Menus::PLAYING
      return press_periodically(:a) if tally_showing?(game)

      floor = game.var(:floor)
      lives = game.var(:lives)
      if lost?(game) || (@one_life && @lives && lives < @lives)
        finish_run(won: false)
        raise Lost, "The pilot lost its last life on floor #{floor + 1 + @first_floor}, on frame #{@frame}."
      end
      return finish_run(won: true) if @one_life && floor_started_over?(game, lives)

      watch_for_stuck(game, floor)
      give_up_without_rounds(game, floor)

      # Dying puts the floor back as it was, and a life won by score or by a pickup changes nothing.
      if floor != @floor || lives < @lives
        report_floor(game, floor, lives)
        begin_floor(floor)
      end
      @lives = lives
      @run_log&.record(game, floor: floor + @first_floor, level: @levels.fetch(floor), report: @reports.fetch(floor), frame: @frame,
                             tactic: @floor_play.tactic, difficulty: @difficulty)
      return [] if game.var(:health) <= 0
      return @buttons unless advance_pass(game)

      @buttons = @floor_play.choose_buttons(game, pass: @pass)
    end

    # What to hold on the screens after the win, or :done when they are over: the summary and each
    # page of the article, which a person reads before pressing on, and a name for the table if the
    # run earned a row.
    def ending_buttons(game)
      screen = game.var(:menus_screen)
      return name_buttons if screen == Menus::NAMING
      return :done unless [Menus::WINNING, Menus::ARTICLE].include?(screen)

      reading_buttons(screen)
    end

    private

    # Counts one frame, and says whether it began a new pass.
    def advance_pass(game)
      return false if game.passes == @passes_seen

      @passes_seen = game.passes
      @pass += 1
      true
    end

    # Tells the run log once, and answers :done for the steering.
    def finish_run(won:)
      @run_log&.finish(won: won, frame: @frame) unless @finished
      @finished = true
      :done
    end

    # A CARTRIDGE OF ONE FLOOR STARTS IT AGAIN when its lift is pulled, with no screen between and the
    # floor's number the same, so the only sign is the player back at the start in one jump. With no
    # life lost that is the floor finished.
    FLOOR_START_JUMP_CELLS = 3

    def floor_started_over?(game, lives)
      at = [game.var(:px).to_f, game.var(:py).to_f]
      jumped = @last_at && @lives == lives && ((at[0] - @last_at[0]).abs + (at[1] - @last_at[1]).abs) > FLOOR_START_JUMP_CELLS
      @last_at = at
      jumped
    end

    # A WATCHDOG. Two minutes of play in which nothing the run could be waiting for changes, not the
    # cell it stands in, its health or its rounds, nor any man's hit points, is a pilot stuck, and the
    # run ends there saying so rather than playing on to the floor's frame limit.
    STUCK_FRAMES = 2 * 60 * 60

    def watch_for_stuck(game, floor)
      now = [game.var(:px).to_i, game.var(:py).to_i, game.var(:health), game.var(:ammo), @floor_play&.men_hit_points]
      if now != @unchanged
        @unchanged = now
        @unchanged_since = @frame
      end
      return if @frame - @unchanged_since < STUCK_FRAMES

      @run_log&.stuck(floor: floor + @first_floor, frame: @frame, tactic: @floor_play&.tactic)
      finish_run(won: false)
      raise Lost, "The pilot was stuck on floor #{floor + 1 + @first_floor} at #{now[0]},#{now[1]}, " \
                  "#{@floor_play&.tactic}, for two minutes to frame #{@frame}."
    end

    # THE KNIFE ALONE IS A RUN LOST on the hardest setting: a man has to be walked up to, a cell away,
    # where his shot takes up to 63 (T_Shoot), and floors there hold rooms of seven. So with no
    # rounds left the run ends saying so. Short of rounds it fetches the men's dropped clips first
    # (FloorPlay::ROUNDS_LOW); this is what is left when there were none to fetch.
    def give_up_without_rounds(game, floor)
      return unless @difficulty == HARDEST_DIFFICULTY && game.var(:ammo).zero? && game.var(:health).positive?

      finish_run(won: false)
      raise Lost, "The pilot ran out of rounds on floor #{floor + 1 + @first_floor}, on frame #{@frame}."
    end

    # A won game ends through the same flag as a lost one.
    def lost?(game) = game.var(:game_over) != 0 && game.var(:episode_won).zero?

    # A cartridge of one floor has no screen between floors.
    def tally_showing?(game) = game.var?(:tally_showing) && game.var(:tally_showing) != 0

    def menu_buttons(screen)
      return press_periodically(:a) unless screen == Menus::DIFFICULTY && @difficulty.positive?

      @difficulty_frames += 1
      waited = @difficulty_frames - SCREEN_SETTLE_FRAMES
      return [] if waited.negative?
      return press_periodically(:a) if waited >= @difficulty * HELD_PRESS_SPACING_FRAMES

      (waited % HELD_PRESS_SPACING_FRAMES) < HELD_PRESS_FRAMES ? [:down] : []
    end

    # A reader's own count of frames, for the script waits on these screens with nobody asking.
    def reading_buttons(screen)
      @reading_frames = 0 if screen != @reading_screen
      @reading_screen = screen
      @reading_frames += 1
      return [] if @reading_frames < ENDING_SCREEN_FRAMES

      @reading_frames = 0 if @reading_frames >= ENDING_SCREEN_FRAMES + PRESS_FRAMES
      [:a]
    end

    # The name a press at a time, and A again for as long as the screen stays up.
    def name_buttons
      @name_frames += 1
      press, held_for = (@name_frames - SCREEN_SETTLE_FRAMES).divmod(HELD_PRESS_SPACING_FRAMES)
      return [] if press.negative? || held_for >= HELD_PRESS_FRAMES

      [NAME_PRESSES.fetch(press, :a)]
    end

    def press_periodically(button, every: MENU_PRESS_EVERY_FRAMES) = (@frame % every) < PRESS_FRAMES ? [button] : []

    def report_floor(game, floor, lives)
      lives_left = lives == 1 ? "1 life" : "#{lives} lives"
      @log.puts(if floor == @floor
                  "BJ died on floor #{floor + 1 + @first_floor}: #{lives_left} left"
                else
                  "floor #{floor + 1 + @first_floor} starts: #{lives_left}, health #{game.var(:health)}, ammo #{game.var(:ammo)}"
                end)
    end

    def begin_floor(floor)
      @floor = floor
      @buttons = []
      @floor_play = FloorPlay.new(level: @levels.fetch(floor), report: @reports.fetch(floor), scenery: @scenery.fetch(floor),
                                  strategy: Strategy.for(@difficulty, floor_number: floor + 1 + @first_floor))
    end
  end
end
