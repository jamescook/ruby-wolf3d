# frozen_string_literal: true

require_relative "test_helper"

# WHERE THE VIEW AND THE BAR GO, on the screen the build is for.
#
# The original was drawn for a screen of 320 by 200, and a screen that big gets the original's own
# places: the view in the window its default size makes, a frame round it, and the bar along the
# bottom forty rows. The Advance's 240 by 160 is too small for that, and keeps the layout it has: the
# view across the whole width above a bar of 32 rows.
#
# The big screen is played on the interpreter, built for a computer whose screen is 320 by 200
# (VBlank's `screen :bitmap, size:`), which is the only way to have one before the game builds for a
# console with that screen.
class TestScreenLayout < Minitest::Test
  include Wolf3DTest

  FP = Wolf3D::FirstPerson
  Layout = Wolf3D::ScreenLayout

  # The original's default view, out of wolf4sdl. ReadConfig starts viewsize at 19 (wl_main.cpp),
  # and SetViewSize makes the view 19 * 16 = 304 across and 19 * 16 * HEIGHTRATIO (0.5) = 152 down
  # (wl_main.cpp). It sits in the middle of what the bar leaves: viewscreenx = (320 - 304) / 2 = 8,
  # viewscreeny = (200 - STATUSLINES - 152) / 2 = 4, with STATUSLINES 40 (wl_def.h). The bar is drawn
  # at screenHeight - STATUSLINES, which is 160 (StatusDrawPic, wl_agent.cpp).
  ORIGINAL_VIEW = [8, 4, 304, 152].freeze
  ORIGINAL_BAR = [160, 40].freeze

  # The frame round the view, out of DrawPlayBorder (wl_game.cpp): the screen above the bar is
  # filled with bordercol, VIEWCOLOR 0x7f (wl_menu.h); then a line of colour 0 above the view and to
  # its left, and one of bordercol - 2 below it and to its right.
  BORDER = 0x7f
  EDGE_DARK = 0
  EDGE_LIGHT = BORDER - 2

  def test_the_advance_keeps_the_view_across_the_whole_screen_above_its_bar
    layout = Layout.for(240, 160)

    assert_equal [0, 0, 240, 160 - Wolf3D::StatusBar::HEIGHT], view_of_layout(layout)
    assert_equal [160 - Wolf3D::StatusBar::HEIGHT, Wolf3D::StatusBar::HEIGHT], [layout.bar_top, layout.bar_h]
    refute layout.holds_original?, "320 by 200 does not fit on 240 by 160"
  end

  def test_a_screen_of_320_by_200_has_the_originals_view_and_bar
    layout = Layout.for(320, 200)

    assert_equal ORIGINAL_VIEW, view_of_layout(layout)
    assert_equal ORIGINAL_BAR, [layout.bar_top, layout.bar_h]
    assert layout.holds_original?
  end

  def test_a_320_by_200_build_draws_the_view_in_the_originals_window
    screen = big_screen

    assert_equal FP::CEILING, screen.pixel(160, 5), "the ceiling starts inside the window"
    assert_equal FP::FLOOR_COLOR, screen.pixel(160, 154), "and the floor reaches its bottom row"
    assert_equal colour(BORDER), screen.pixel(160, 1), "above the window is the frame"
    assert_equal colour(EDGE_DARK), screen.pixel(160, 3), "with a dark line along the window's top"
    assert_equal colour(EDGE_LIGHT), screen.pixel(160, 156), "and a light one along its bottom"
    assert_equal colour(BORDER), screen.pixel(160, 158), "and the frame again under that"
    assert_equal colour(BORDER), screen.pixel(3, 80), "the frame at the left"
    assert_equal colour(EDGE_DARK), screen.pixel(7, 80), "with the dark line beside the window"
    assert_equal colour(EDGE_LIGHT), screen.pixel(312, 80), "and the light line at the right"
    assert_equal colour(BORDER), screen.pixel(316, 80), "and the frame at the right"
  end

  def test_a_320_by_200_build_puts_the_bar_along_the_bottom_forty_rows
    screen = big_screen
    ground = colour(Wolf3D::StatusBar::GROUND)

    assert_equal ground, screen.pixel(2, 160), "the bar starts at row 160"
    assert_equal ground, screen.pixel(317, 199), "and fills the bottom right corner"
    refute_equal ground, screen.pixel(2, 159), "the row above it is the frame"
  end

  private

  def view_of_layout(layout) = [layout.view_x, layout.view_y, layout.view_w, layout.view_h]

  def colour(index) = Wolf3D::Palette.game[index]

  # The fixture's one room, built for a computer whose screen is 320 by 200, after a few frames.
  def big_screen
    Ractor.current[:screen_layout_big_screen] ||= begin
      program = view_of(fixture_level, standing: false, size: [320, 200])
      Reference.new.run(program, frames: 3).screen
    end
  end
end
