# frozen_string_literal: true

module Wolf3D
  # The frame round a view smaller than the screen, as the original draws it while you play (wolf4sdl:
  # wl_game.cpp, DrawPlayBorder). The screen above the bar is the border colour, VIEWCOLOR (wl_menu.h),
  # and the window is cut into it with a dark line along its top and left and a light one along its
  # bottom and right, so it looks sunk into the frame.
  #
  # A screen whose view is as wide as it is and reaches the bar, as the Advance's does, has no frame,
  # and builds none of this.
  #
  # The original fills the window as well. Here the view paints every pixel of it each pass, so the
  # frame is painted round the window and never over it. Like the bar, it is painted when the game
  # starts and again after another screen has had the picture (#painted_over): a menu, the screen
  # between floors, or the death cam's words.
  class PlayBorder
    # The colour round the view, which the original's border lines are counted from.
    VIEW_COLOR = 0x7f

    def initialize(build:)
      @b = build
      @screen = ScreenLayout.of(build)
      # The screen keeps two pictures and shows them in turn, so a change has to reach both;
      # `redraw_on_change` counts that.
      @picture = @b.redraw_on_change(:play_border) { paint }
      @picture.changed
    end

    def draw = @picture.draw

    # Another screen has had the picture, so the frame is painted again.
    def painted_over = @picture.changed

    private

    def paint
      s = @screen
      x = s.view_x
      y = s.view_y
      right = x + s.view_w
      below = y + s.view_h
      ground = colour(VIEW_COLOR)
      @b.fill_rect 0, 0, s.screen_w, y, ground
      @b.fill_rect 0, below, s.screen_w, s.bar_top - below, ground
      @b.fill_rect 0, y, x, s.view_h, ground
      @b.fill_rect right, y, s.screen_w - right, s.view_h, ground
      @b.fill_rect x - 1, y - 1, s.view_w + 1, 1, colour(0)                 # Upper border
      @b.fill_rect x, below, s.view_w + 1, 1, colour(VIEW_COLOR - 2)        # Lower border
      @b.fill_rect x - 1, y - 1, 1, s.view_h + 1, colour(0)                 # Left border
      @b.fill_rect right, y - 1, 1, s.view_h + 2, colour(VIEW_COLOR - 2)    # Right border
      @b.fill_rect x - 1, below, 1, 1, colour(VIEW_COLOR - 3)               # Lower left highlight
    end

    def colour(index) = Palette.game[index]
  end
end
