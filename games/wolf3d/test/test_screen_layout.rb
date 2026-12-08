# frozen_string_literal: true

require_relative "test_helper"

# Where the view and the bar go, on the screen the build is for.
#
# The original was drawn for a screen of 320 by 200, and that screen gets the original's own places:
# the view in the window its default size makes, a frame round it, and the bar along the bottom forty
# rows. Every other screen is fitted: the Advance's 240 by 160 keeps the layout it has, the view
# across the whole width above a bar of 32 rows.
#
# The original's screen is played on the interpreter, built for a computer whose screen is 320 by 200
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

    assert_equal [0, 0, 240, 128], view_of_layout(layout)
    assert_equal [128, 32], [layout.bar_top, layout.bar_h]
    refute layout.original_screen?, "320 by 200 does not fit on 240 by 160"
  end

  def test_a_screen_of_320_by_200_has_the_originals_view_and_bar
    layout = Layout.for(320, 200)

    assert_equal ORIGINAL_VIEW, view_of_layout(layout)
    assert_equal ORIGINAL_BAR, [layout.bar_top, layout.bar_h]
    assert layout.original_screen?
  end

  # A screen bigger than the original's is not laid out as the original: the original scales its
  # pictures up to such a screen (wolf4sdl: id_vl.cpp, scaleFactor), and the places here are the
  # original's at 320 by 200 alone. So 640 by 480 is fitted, as the Advance's screen is.
  def test_a_screen_bigger_than_the_originals_is_fitted
    layout = Layout.for(640, 480)

    refute layout.original_screen?
    assert_equal [0, 0, 640, 448], view_of_layout(layout)
    assert_equal [448, 32], [layout.bar_top, layout.bar_h]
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

  # THE ORIGINAL'S FIELD OF VIEW on the original's screen. CalcProjection (wolf4sdl: wl_main.cpp)
  # gives the pixel i places from the middle of the view the angle atan(i * VIEWGLOBAL / viewwidth /
  # facedist), with VIEWGLOBAL 0x10000 and facedist FOCALLENGTH 0x5700 + MINDIST 0x5800 (wl_def.h).
  # So the edge of the view is atan(0x8000 / 0xAF00) from the middle, about 36 degrees, whatever
  # the view's width.
  #
  # Stood in the walled field facing east, the corner where the far wall meets the wall on the left
  # is at that angle's tangent from the middle, scaled to the half view's 152 pixels. Read off the
  # screen as the column where the far wall's shade starts.
  FACEDIST = 0x5700 + 0x5800
  VIEWGLOBAL = 0x10000

  def test_a_320_by_200_build_sees_the_originals_field_of_view
    eye_x = 3.5
    eye_y = 8.5
    far_wall = Field::SIDE - 1                   # The inside face of the east wall
    left_wall = 1                                # ...and of the north wall
    tangent = (eye_y - left_wall) / (far_wall - eye_x)
    half = ORIGINAL_VIEW[2] / 2
    expected = ORIGINAL_VIEW[0] + half - (half * tangent * FACEDIST / (VIEWGLOBAL / 2))

    assert_in_delta expected, far_wall_starts_at(corner_screen), Wolf3D::FirstPerson::COLUMN_W,
                    "the corner lands where the original's projection puts it"
  end

  private

  def view_of_layout(layout) = [layout.view_x, layout.view_y, layout.view_w, layout.view_h]

  # The first column from the left of the view where the row just under the eye line shows the far
  # wall's face. The fixture paints a wall's lit picture in ink 16 (20 on its diagonal) and its dark
  # one in 24 (28), so the shade says which face a column shows.
  def far_wall_starts_at(screen)
    row = ORIGINAL_VIEW[1] + (ORIGINAL_VIEW[3] / 2) + 1
    shade = { colour(16) => :lit, colour(20) => :lit, colour(24) => :dark, colour(28) => :dark }
    far = shade.fetch(screen.pixel(160, row))
    (ORIGINAL_VIEW[0]...160).find { |x| shade[screen.pixel(x, row)] == far }
  end

  # Stood at (3, 8) of the walled field, facing east, on the original's screen.
  def corner_screen
    Ractor.current[:screen_layout_corner_screen] ||= begin
      program = view_of(arena(player: [3, 8]), standing: false, size: [320, 200])
      Reference.new.run(program, frames: 3).screen
    end
  end

  def colour(index) = Wolf3D::Palette.game[index]

  # The fixture's one room, built for a computer whose screen is 320 by 200, after a few frames.
  def big_screen
    Ractor.current[:screen_layout_big_screen] ||= begin
      program = view_of(fixture_level, standing: false, size: [320, 200])
      Reference.new.run(program, frames: 3).screen
    end
  end
end
