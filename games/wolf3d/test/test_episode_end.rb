# frozen_string_literal: true

require_relative "test_helper"

# AFTER AN EPISODE IS WON: the summary, read out of Victory (wl_inter.cpp), and the article it ends on,
# read out of EndText and the commands PageLayout obeys (wl_text.cpp).
class TestEpisodeEnd < Minitest::Test
  include Wolf3DTest

  Menus = Wolf3D::Menus
  Article = Wolf3D::EndArticle
  Records = Wolf3D::FloorRecords
  Release = Wolf3D::Fixture::Release

  WON_BY = 20
  ON_THE_SUMMARY = WON_BY + 30

  SAMPLE = "^P\r\n^G16,16,5\r\n^C7eCONGRATULATIONS!\r\n^C00\r\nYou run out of the castle.\r\n^P\r\n^c7eMORE\r\n^c00\r\nAnd in episode three.\r\n^E"
  EVEN = ->(_) { 6 }

  def test_an_article_has_its_two_pages_with_the_commands_gone
    pages = Article.pages(SAMPLE, width: 216, lines: 11, &EVEN)

    assert_equal 2, pages.length
    assert_includes pages[0], "CONGRATULATIONS!"
    assert_includes pages[1], "And in episode three."
    refute pages.flatten.any? { |line| line.include?("^") }, "no command reaches the page"
  end

  def test_a_long_line_wraps_a_word_at_a_time
    pages = Article.pages("^P\nabcd abcd abcd\n^E", width: 60, lines: 11, &EVEN)

    assert_equal ["abcd abcd", "abcd"], pages[0]
  end

  def test_a_page_too_long_for_the_screen_goes_on_to_another
    pages = Article.pages("^P\none\ntwo\nthree\n^E", width: 216, lines: 2, &EVEN)

    assert_equal [%w[one two], %w[three]], pages
  end

  def test_nothing_at_all_is_no_pages
    assert_empty Article.pages("", width: 216, lines: 11, &EVEN)
  end

  # THE AVERAGES ARE OVER ALL EIGHT FLOORS, whichever you played (LRpack). Eighty per cent on one floor
  # and nothing on seven is ten.
  def test_winning_puts_up_the_sum_of_the_episode
    run = won(ON_THE_SUMMARY)

    assert_equal Menus::WINNING, run[:menus_screen]
    assert_equal [10, 5, 2], [run[:episode_end_kill], run[:episode_end_secret], run[:episode_end_treasure]]
    assert_equal [1, 5], [run[:episode_end_minutes], run[:episode_end_seconds]]
  end

  # VW_FadeOut in GameLoop's ex_victorious: the view goes to black with no words over it, and not to
  # the menus' dark red. The bar stays white where its figures are, so the words are looked for above it.
  def test_winning_leaves_the_view_on_a_black_fade_with_no_words
    run = Reference.new
    leaving = []
    run.input_each_frame do |f|
      if run[:episode_won] == 1 && run[:menus_screen] == Menus::PLAYING
        leaving << (0...160).flat_map { |y| (0...240).map { |x| run.screen.pixel(x, y) } }
      end
      f < WON_BY ? [:down] : []
    end
    run.run(cartridge(:wins), frames: ON_THE_SUMMARY)

    assert_operator leaving.length, :>=, 20, "the fade takes as long as VW_FadeOut"
    above_the_bar = leaving.first.first(240 * Wolf3D::FirstPerson::VIEW_H)
    refute above_the_bar.include?(0x7fff), "no white words over the view"
    assert_equal 0, leaving.last.count { |pixel| (pixel & 0x1f) > 3 }, "the last of it is black, not the menus' red"
  end

  # A COPY WITH NO ARTICLE, which is what the fixture is, goes on to the table.
  def test_a_press_goes_on_to_the_high_scores
    run = won(ON_THE_SUMMARY + 40) { |f| f == ON_THE_SUMMARY + 2 ? [:a] : [] }

    assert_includes [Menus::SCORES, Menus::NAMING], run[:menus_screen]
  end

  def test_a_new_game_forgets_the_last_ones_floors
    assert_equal [0] * Records::FLOORS, Reference.new.run(cartridge(:new_game), frames: 6).list(:floor_kill_ratio)
  end

  # The original's layout, out of wolf4sdl: wl_inter.cpp, Victory. Write takes its place in 8-pixel
  # cells and draws a letter 16 wide, a colon or ! 8 wide, and a space as a letter's room. RATIOX is 6,
  # RATIOY 14, TIMEX 14 and TIMEY 8. The screen is 320 by 160, the 200 less the status bar.
  #
  # The first picture of each row, where the original puts it. The time's first digit is at
  # TIMEX * 8 + 1, which is 113; this screen starts a picture only on an even column, so it is one to
  # the left. Booted on the screen, nothing has been played, so the time is 00:00.
  FIRST_PICTURES = {
    bj_wins: [8, 4],      # VWB_DrawPic (8, 4, L_BJWINSPIC)
    tally_y: [144, 16],   # Write (18, 2, STR_YOUWIN)
    tally_t: [112, 48],   # Write (TIMEX, TIMEY - 2, STR_TOTALTIME)
    tally_0: [112, 64],   # VWB_DrawPic (TIMEX * 8 + 1, TIMEY * 8, L_NUM0PIC + min / 10)
    tally_a: [96, 96],    # Write (12, RATIOY - 2, "averages")
    tally_k: [112, 112],  # Write (RATIOX + 8, RATIOY, STR_RATKILL)
    tally_s: [80, 128]    # Write (RATIOX + 4, RATIOY + 2, STR_RATSECRET)
  }.freeze
  # Write (RATIOX, RATIOY + 4, STR_RATTREASURE). Its own entry, since its T is the same picture as
  # TOTAL TIME's.
  TREASURE = [:tally_t, 48, 144].freeze

  # Each row whole, as x, y, width and height on the original's screen. The ratios' % starts at
  # x 240 and end at 256, sixteen cells after KILL's K: "kill    %" in foreign.h.
  ROWS = {
    bj: [8, 4, 88, 88],
    you_win: [144, 16, (7 * 16) + 8, 16],
    total_time: [112, 48, 10 * 16, 16],
    time: [112, 64, (4 * 16) + 8, 16],
    averages: [96, 96, 8 * 16, 16],
    kill: [112, 112, 256 - 112, 16],
    secret: [80, 128, 256 - 80, 16],
    treasure: [48, 144, 256 - 48, 16]
  }.freeze

  # What the screen showed at one moment of the drift: the window's offset, the window and the bar.
  Moment = Data.define(:offset, :screen, :bar)
  # A whole cycle: the offset every frame, and the moments at the start and at the far end.
  Cycle = Data.define(:offsets, :start, :far_end)

  # The window the screen shows of that layout: the screen above the bar.
  WINDOW = [Wolf3D::FirstPerson::ACROSS, Wolf3D::FirstPerson::VIEW_H].freeze
  # ...and on a screen of the original's 320 by 200, the 160 rows above its 40-row bar.
  ORIGINAL_WINDOW = [320, 160].freeze

  # The original's layout, less the drift: at the top-left, where the drift starts, BJ and the rows
  # that fit are where the original puts them; at the bottom-right, where it goes, they are as far up
  # and to the left as the drift has gone. Each picture is compared whole, as far as the window shows
  # it, so a letter's box over BJ is caught as well as BJ in the wrong place.
  def test_the_screen_is_the_original_layout_seen_through_a_drifting_window
    cycle = won_screen
    { start: [[0, 0], cycle.start], far_end: [far_corner, cycle.far_end] }.each do |moment, (offset, seen)|
      assert_equal offset, seen.offset, "the drift's #{moment}"
      pictures_at(offset).each do |name, x, y|
        assert_picture_at seen.screen, name, x, y, "#{name} at #{seen.offset}"
      end
    end
  end

  # The bar stays under the screen, as it does under the original's, which clears only the 320 by
  # 160 above it (Victory's VWB_Bar). Booted straight onto the screen, there is no game before it
  # to have painted the bar, so the screen paints it itself, and the drift leaves it alone.
  def test_the_bar_shows_under_the_screen_booted_on
    playing = read_bar_while_playing

    assert_operator playing.uniq.length, :>, 1, "the bar is drawn while playing"
    assert_equal playing, won_screen.start.bar, "the bar at the drift's start"
    assert_equal playing, won_screen.far_end.bar, "the bar at the drift's far end"
  end

  # ON A SCREEN THAT HOLDS THE ORIGINAL'S, nothing drifts. The window is the original's whole 320 by
  # 160 above the bar, and at the moment the Advance's window has drifted to its far corner, every
  # picture is still where Victory puts it.
  def test_a_screen_that_holds_the_original_shows_its_layout_whole_and_still
    run = Reference.new.input_each_frame { |f| WonScene.keys(f) }
    run.run(original_screen_won, frames: WonScene::END_FRAME)
    screen = window_pixels(run, ORIGINAL_WINDOW)

    pictures_at([0, 0], ORIGINAL_WINDOW).each do |name, x, y|
      assert_picture_at screen, name, x, y, "#{name} on 320 by 200", window: ORIGINAL_WINDOW
    end
  end

  # Over a whole cycle every row of the original is seen whole at some frame, BJ included.
  def test_every_row_of_the_original_is_seen_whole_in_one_cycle
    offsets = won_screen.offsets.uniq

    ROWS.each do |row, (x, y, wide, tall)|
      seen = offsets.any? do |across, down|
        x - across >= 0 && y - down >= 0 && x + wide - across <= WINDOW[0] && y + tall - down <= WINDOW[1]
      end
      assert seen, "#{row} is never seen whole; offsets seen: #{offsets.minmax}"
    end
  end

  private

  def far_corner = [Wolf3D::EpisodeEnd::DRIFT_ACROSS, Wolf3D::EpisodeEnd::DRIFT_DOWN]

  # Every first picture that falls at least partly inside the window at +offset+, at its place on
  # the screen.
  def pictures_at((across, down), window = WINDOW)
    firsts = FIRST_PICTURES.map { |name, (x, y)| [name, x, y] } + [TREASURE]
    firsts.map { |name, x, y| [name, x - across, y - down] }.select do |name, x, y|
      wide, tall = art.size(name)
      x + wide > 0 && y + tall > 0 && x < window[0] && y < window[1]
    end
  end

  # +name+'s pixels on +screen+ with its top-left at +x+, +y+, as far as the window shows it.
  def assert_picture_at(screen, name, x, y, message, window: WINDOW)
    picture = art.picture(name, Wolf3D::Palette.game)
    wide = picture[:width]
    wrong = []
    picture[:height].times do |row|
      wide.times do |column|
        at_x = x + column
        at_y = y + row
        next unless at_x.between?(0, window[0] - 1) && at_y.between?(0, window[1] - 1)

        wrong << [at_x, at_y] unless screen[(at_y * window[0]) + at_x] == picture[:data][(row * wide) + column]
      end
    end
    assert_empty wrong.first(4), "#{message}: #{wrong.length} pixels differ"
  end

  # The screen booted on, played a whole cycle of its drift with nothing pressed: the window's offset
  # every frame, and what it showed halfway through each end's wait.
  def won_screen
    Ractor.current[:episode_end_won_screen] ||= begin
      scene = WonScene
      run = Reference.new
      offsets = []
      moments = {}
      run.input_each_frame do |f|
        offset = [run[:episode_end_pan_pairs] * 2, run[:episode_end_pan_rows]]
        offsets << offset
        { scene::START_FRAME => :start, scene::END_FRAME => :far_end }[f]&.then do |moment|
          moments[moment] = Moment.new(offset: offset, screen: window_pixels(run), bar: bar_pixels(run))
        end
        scene.keys(f)
      end
      run.run(cartridge(:booted), frames: scene::CYCLE_FRAMES)
      Cycle.new(offsets: offsets, **moments)
    end
  end

  def window_pixels(run, window = WINDOW)
    (0...window[1]).flat_map { |y| (0...window[0]).map { |x| run.screen.pixel(x, y) } }
  end

  def bar_pixels(run)
    (WINDOW[1]...Wolf3D::FirstPerson::DOWN).flat_map { |y| (0...WINDOW[0]).map { |x| run.screen.pixel(x, y) } }
  end

  # The bar as the game paints it while it is being played, before anything is won.
  def read_bar_while_playing
    run = Reference.new
    run.run(cartridge(:wins), frames: WON_BY / 2)
    bar_pixels(run)
  end

  def art = Ractor.current[:episode_end_art] ||= Wolf3D::MenuArt.of(fixture.pictures)

  def won(frames)
    Reference.new.input_each_frame { |f| f < WON_BY ? [:down] : (block_given? ? yield(f) : []) }
             .run(cartridge(:wins), frames: frames)
  end

  def fixture = @fixture ||= Release.new(set: "WL6", walls: (Wolf3D::Elevator::PULLED * 2) + 2)

  # The screen that says you won on a screen of the original's 320 by 200, as films/original_won.rb
  # shows it (OriginalScreenScene).
  def original_screen_won
    Ractor.current[:episode_end_original_screen] ||= Wolf3DTest::OriginalScreenScene::Programs.new.won
  end

  def cartridge(way)
    Ractor.current[:"episode_end_#{way}"] ||= begin
      art = self.art
      view_of(way_out_level, sound: 1, lettering: art) do |b, view, settings|
        menus = Menus.new(build: b, view: view, art: art, palette: Wolf3D::Palette.game, settings: settings,
                          starting_on: way == :booted ? Menus::WINNING : Menus::PLAYING)
        once = b.var :_test_once, 0
        b.game_loop do
          if once == 0
            once = 1
            if way == :wins
              b.call :test_filled_records
            elsif way == :new_game
              view.records.record(0, kill: 80, secret: 40, treasure: 16)
              view.records.start_again
            end
          end
          menus.update
        end
        b.func(:test_filled_records) do
          view.records.record(0, kill: 80, secret: 40, treasure: 16)
          view.records.seconds[0] = 65
        end
      end
    end
  end
end
