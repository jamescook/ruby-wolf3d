# frozen_string_literal: true

module Wolf3D
  # WHAT COMES AFTER YOU HAVE WON: the screen that says so, with the time you took over the episode
  # and what you averaged (Victory, wl_inter.cpp), and then the article the episode ends on.
  class EpisodeEnd
    # The summary (wl_inter.cpp, Victory): the three ratios averaged over the episode's floors, and
    # the time they took.
    game_variables kill: :episode_end_kill, secret: :episode_end_secret, treasure: :episode_end_treasure,
                   minutes: :episode_end_minutes, seconds: :episode_end_seconds, saved: false
    # The article: the page showing, and the first page past this episode's last.
    game_variables page: :episode_end_page, last_page: :episode_end_last_page, saved: false
    # #paint_page: where the page's letters begin in the table, and the letter being drawn.
    game_variables base: :episode_end_base, code: :episode_end_code, saved: false
    # #step_drift: frames into the drift's cycle, and how far the window has gone across the layout,
    # in pairs of pixels, and down it, in rows.
    game_variables drift_frame: :episode_end_drift_frame, pan_pairs: :episode_end_pan_pairs,
                   pan_rows: :episode_end_pan_rows, saved: false

    YOU_WIN = "YOU WIN!"
    TOTAL_TIME = "TOTAL TIME"
    AVERAGES = "AVERAGES"
    RATIOS = %w[KILL SECRET TREASURE].freeze

    PRINTED = Ractor.make_shareable(([YOU_WIN, TOTAL_TIME, AVERAGES] + RATIOS).join.delete(" ").chars.uniq +
                                    (0..9).map(&:to_s) + ["%", ":"])

    LETTER = BigLettering::LETTER
    # The ground, the original's VIEWCOLOR.
    GROUND = Tally::GROUND

    # ### The original's layout
    #
    # The places are the original's own (wolf4sdl: wl_inter.cpp, Victory), on its screen of 320 by
    # 160, which is its 320 by 200 less the status bar. Write takes its place in 8-pixel cells, so
    # Write (18, 2, ...) starts at x 144, y 16; it draws a letter 16 wide, a colon or ! 8 wide, and
    # leaves a letter's room for a space. The defines it lays the screen out by are RATIOX 6,
    # RATIOY 14, TIMEX 14 and TIMEY 8.
    #
    # Nothing is squeezed: BJ and the words keep these places. On the original's screen
    # (ScreenLayout#original_screen?) they are all shown at once and nothing moves. On any other,
    # the window the player sees, the 240 by 128 above the Advance's bar, drifts over them
    # (#step_drift).
    BJ_X = 8                 # VWB_DrawPic (8, 4, L_BJWINSPIC)
    BJ_Y = 4
    WIN_BANNER_X = 18 * 8       # Write (18, 2, STR_YOUWIN)
    WIN_BANNER_Y = 2 * 8
    TOTAL_TIME_X = 14 * 8    # Write (TIMEX, TIMEY - 2, STR_TOTALTIME)
    TOTAL_TIME_Y = 6 * 8
    # The time is two pictures of digits, a colon and two more, at TIMEY. The first digit is at
    # TIMEX * 8 + 1, which is 113, and the seconds' at 153: a picture on this screen starts only on
    # an even column, so both go one to the left. The colon is written at the 8-pixel cell the
    # digits have reached, 144, which is even already.
    CLOCK_Y = 8 * 8
    MINUTES_X = 112          # The original's 113
    CLOCK_COLON_X = 18 * 8
    SECONDS_X = 152          # The original's 153, past two digits and the colon
    AVERAGES_X = 12 * 8      # Write (12, RATIOY - 2, "averages")
    AVERAGES_Y = 12 * 8
    # Write (RATIOX + 8, RATIOY, STR_RATKILL) and the two under it, each starting further left.
    RATIO_PLACES = Ractor.make_shareable([[14 * 8, 14 * 8], [10 * 8, 16 * 8], [6 * 8, 18 * 8]])
    # A ratio is written at (RATIOX + 24 - digits * 2) cells, so it ends at cell 30 however many
    # digits it has: drawn here as three places standing against the right of their room. The %
    # closes each STR_RAT string ("kill    %", foreign.h), and every one lands on cell 30 too.
    FIGURES_X = (30 * 8) - (3 * LETTER)
    PERCENT_X = 30 * 8

    # ### The drift
    #
    # The layout is too big for our screen both ways, 320 by 160 against 240 by 128, so the window
    # drifts over it as the title's does (Menus#show), but down as well as across. The path is a
    # staircase along one straight line from the top-left, where BJ is, to the bottom-right of the
    # words: 48 pixels across and 32 down. The words go no further right than x 272 (TOTAL TIME's end), so the window
    # never needs to show the last 32 columns, where the original draws only its time code.
    #
    # On that line every row is seen whole at some point. YOU WIN, the row that makes the line
    # steep enough, needs the window 24 across before it is 16 down, and halfway along it is.
    #
    # It moves one row a step, and two pixels across on three steps in four: the screen holds two
    # pixels a place, so across can only move in pairs. A step every six frames is ten rows a
    # second, a little faster than the title, which has longer to drift in.
    #
    # The title goes out and back once, but this screen stays until a press, so the drift goes
    # round and round: it waits at the top-left, drifts to the bottom-right, waits there, and
    # drifts home. The first wait is half of each one after, so the first sight of the screen is
    # BJ and YOU WIN in the original's corner for two seconds.
    DRIFT_STEPS = 32
    DRIFT_STEP_FRAMES = 6
    DRIFT_WAIT_STEPS = 20
    DRIFT_ACROSS = DRIFT_STEPS * 3 / 4 * 2
    DRIFT_DOWN = DRIFT_STEPS
    # Steps from home to the middle of the far wait, which is half the cycle.
    DRIFT_HALF_STEPS = DRIFT_WAIT_STEPS + DRIFT_STEPS + DRIFT_WAIT_STEPS
    DRIFT_CYCLE_FRAMES = 2 * DRIFT_HALF_STEPS * DRIFT_STEP_FRAMES

    MOST_MINUTES = 99 # past this the original shows 99:99

    # AN ARTICLE PAGE, with room for each line and every line kept in a table.
    TEXT_X = 12
    TEXT_Y = 8
    TEXT_WIDTH = 216
    LINES = 11
    LINE_STEP = 13
    COLUMNS = 40

    # +letters+ is the small alphabet, +lettering+ the big one, +records+ the floors of the episode,
    # +playthrough+ which floor the episode ended on.
    # +source+ is where the build's articles come from (Source).
    def initialize(build:, art:, letters:, lettering:, records:, playthrough:, floors:, source: Source::BAKED)
      @b = build
      @screen = ScreenLayout.of(build)
      # The original's screen shows its layout whole, and has nothing to drift over.
      @drifts = !@screen.original_screen?
      @letters = letters
      @lettering = lettering
      @records = records
      @playthrough = playthrough # which floor is being played, read as the article opens
      @floors = floors
      @articles = source.article_pages(build, art: art, letters: letters, floors: floors)
      declare
    end

    # WORK OUT THE TIME AND THE AVERAGES, once, as the episode ends.
    def add_up_episode = @b.call(:add_up_episode)

    # One frame of the drift (see "The drift" above), run once a frame the screen is up. The frame
    # counts round the cycle, and the step it has reached is folded back on itself past the middle, so
    # the second half walks home the way the first walked out; the waits are the steps that land
    # outside the walk. The summary is painted again only on a frame the window moved, and a step
    # lasts long enough for that paint to reach both of the tear-free screen's pictures.
    def step_drift
      return unless @drifts

      @drift_frame += 1
      @drift_frame = 0 if @drift_frame >= DRIFT_CYCLE_FRAMES
      step = @drift_frame / DRIFT_STEP_FRAMES
      step = (2 * DRIFT_HALF_STEPS) - step if step > DRIFT_HALF_STEPS
      step = (step - DRIFT_WAIT_STEPS).clamp(0, DRIFT_STEPS)
      if step != @pan_rows
        @pan_rows = step
        @pan_pairs = step * 3 / 4
        @summary.changed
      end
    end

    def draw_summary = @summary.draw

    def draw_page = @page_picture.draw

    # GO TO THE FIRST PAGE OF THE ARTICLE of the episode being played. A copy with no article has none.
    def open_article
      @page = @first_page[@episode_of[@playthrough.floor]]
      @last_page = @first_page[@episode_of[@playthrough.floor] + 1]
      @page_picture.changed
    end

    def article_open = @page < @last_page

    # Turn the page.
    def turn_page
      @page += 1
      @page_picture.changed if article_open
    end

    private

    def declare
      b = @b
      @kill = 0
      @secret = 0
      @treasure = 0
      @minutes = 0
      @seconds = 0

      @page = 0
      @last_page = 0

      @base = 0
      @code = 0
      @drift_frame = 0
      @pan_pairs = 0
      @pan_rows = 0
      declare_articles
      @episode_of = b.table :article_episode, @floors.map { |f| f.index / Floors::PER_EPISODE }, width: :byte
      @summary = b.redraw_on_change(:episode_summary) { paint_summary }
      @page_picture = b.redraw_on_change(:article_page) { paint_page }
      b.func(:add_up_episode, fast: false) { add_up }
    end

    # EVERY ARTICLE'S PAGES, LINES rows of COLUMNS bytes each, and where each episode's start.
    def declare_articles
      tables = @articles.declare
      @first_page = tables.first_page
      @text = tables.text
    end

    # The original's sums and divides by eight whatever you played, and its clock stops at 99:99.
    def add_up
      @kill = 0
      @secret = 0
      @treasure = 0
      @seconds = 0
      @b.repeat(FloorRecords::FLOORS) do |n|
        @kill += @records.kills[n]
        @secret += @records.secrets[n]
        @treasure += @records.treasures[n]
        @seconds += @records.seconds[n]
      end
      @kill = @kill / FloorRecords::FLOORS
      @secret = @secret / FloorRecords::FLOORS
      @treasure = @treasure / FloorRecords::FLOORS
      @minutes = @seconds / 60
      @seconds = @seconds % 60
      if @minutes > MOST_MINUTES
        @minutes = MOST_MINUTES
        @seconds = MOST_MINUTES
      end
      @drift_frame = 0
      @pan_pairs = 0
      @pan_rows = 0
      @summary.changed
    end

    # The original's layout less the drift, inside the screen above the bar, which is left as it is.
    # A picture the drift has moved partly off the window is cut at its edge.
    def paint_summary
      @b.inside 0, 0, @screen.screen_w, @screen.bar_top do
        @b.clear_screen colour
        @b.blit :menu_bj_wins, drift_x(BJ_X), drift_y(BJ_Y)
        @lettering.write YOU_WIN, drift_x(WIN_BANNER_X), drift_y(WIN_BANNER_Y)
        @lettering.write TOTAL_TIME, drift_x(TOTAL_TIME_X), drift_y(TOTAL_TIME_Y)
        draw_time
        @lettering.write AVERAGES, drift_x(AVERAGES_X), drift_y(AVERAGES_Y)
        draw_ratio(0, @kill)
        draw_ratio(1, @secret)
        draw_ratio(2, @treasure)
      end
    end

    # Where a place in the original's layout is on the screen, the drift taken off. Across is worked
    # out from the pairs, so the framework can see the column is even.
    def drift_x(x) = @drifts ? (@pan_pairs * -2) + x : x
    def drift_y(y) = @drifts ? (-@pan_rows) + y : y

    def draw_time
      @lettering.draw_figure @minutes, drift_x(MINUTES_X), drift_y(CLOCK_Y), digits: 2, zeros: true
      @lettering.write ":", drift_x(CLOCK_COLON_X), drift_y(CLOCK_Y)
      @lettering.draw_figure @seconds, drift_x(SECONDS_X), drift_y(CLOCK_Y), digits: 2, zeros: true
    end

    def draw_ratio(row, value)
      x, y = RATIO_PLACES[row]
      @lettering.write RATIOS[row], drift_x(x), drift_y(y)
      @lettering.draw_figure value, drift_x(FIGURES_X), drift_y(y), digits: 3
      @lettering.write "%", drift_x(PERCENT_X), drift_y(y)
    end

    def paint_page
      @b.clear_screen Palette.game[Menus::BACKGROUND]
      @base = @page * LINES * COLUMNS
      @b.repeat(LINES) do |line|
        @letters.start_at(TEXT_X, TEXT_Y + (line * LINE_STEP))
        @b.repeat(COLUMNS) do |n|
          @code = @text[@base + (line * COLUMNS) + n]
          @letters.draw(@code) if @code > 0
        end
      end
    end

    def colour = Palette.game[GROUND]
  end
end
