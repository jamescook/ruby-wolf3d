# frozen_string_literal: true

module Wolf3D
  # Where the view and the bar go, worked out from the size of the screen the build is for.
  #
  # The original was drawn for DOS's screen of 320 by 200, and on that screen this lays the game out
  # as the original does. The view goes in the window the original's default size makes, with a frame
  # round it, and the bar takes the bottom forty rows. That is the plain case.
  #
  # Any other screen gets a layout fitted to it. On the Advance's 240 by 160 the view takes the whole
  # width, and a bar of 32 rows takes the bottom, a fifth of the screen as the original's is. The
  # screens painted for the whole of the original's screen (the title, the credits, the victory
  # screen) drift a window over their pictures there; on 320 by 200 they are shown whole.
  #
  # The original's places hold at exactly 320 by 200 and nowhere else, and that is the whole of
  # it: on DOS the game sets mode 13h, 320 by 200, and never runs on any other screen.
  #
  # Every place is in the screen's pixels. +view_x+ and +view_y+ are the window's top left, and
  # +view_w+ and +view_h+ its size; +bar_top+ is the bar's first row and +bar_h+ how many it takes.
  ScreenLayout = Data.define(:screen_w, :screen_h, :view_x, :view_y, :view_w, :view_h, :bar_top, :bar_h)

  class ScreenLayout
    # The screen the original was drawn for, DOS's mode 13h.
    ORIGINAL_W = 320
    ORIGINAL_H = 200

    # The original's bar is forty rows (wolf4sdl: wl_def.h, STATUSLINES).
    STATUSLINES = 40

    # The original's default view size, which ReadConfig starts a new player at (wolf4sdl:
    # wl_main.cpp, ReadConfig). Each step of it is 16 pixels across.
    VIEW_SIZE = 19
    VIEW_STEP = 16

    # How tall the view is against how wide, at the original's own screen (wolf4sdl: wl_def.h,
    # HEIGHTRATIO).
    HEIGHT_RATIO = 0.5

    # The bar on any other screen: 32 rows, a fifth of the Advance's 160 as the original's is of 200.
    SMALL_BAR_H = 32

    # A strip of the view is this many pixels across, so the view's width is a whole number of them
    # (FirstPerson::COLUMN_W says why four).
    STRIP_W = 4

    # The layout for the screen +build+ is being built for.
    def self.of(build) = self.for(build.screen_width, build.screen_height)

    # ...and for a screen +width+ by +height+.
    def self.for(width, height)
      return original(width, height) if width == ORIGINAL_W && height == ORIGINAL_H

      fitted(width, height)
    end

    # The original's own layout, worked out the way SetViewSize works it out (wolf4sdl: wl_main.cpp)
    # at the default view size: the view is a share of the screen's width and height, its width a
    # multiple of 16 and its height even, and it sits in the middle of what the bar leaves. On 320 by
    # 200 that is a view of 304 by 152 at (8, 4), and the bar at row 160.
    def self.original(width, height)
      view_w = (VIEW_SIZE * VIEW_STEP * width / ORIGINAL_W) & ~(VIEW_STEP - 1)
      view_h = (VIEW_SIZE * VIEW_STEP * HEIGHT_RATIO * height / ORIGINAL_H).to_i & ~1
      bar_top = height - STATUSLINES
      new(screen_w: width, screen_h: height,
          view_x: (width - view_w) / 2, view_y: (bar_top - view_h) / 2, view_w: view_w, view_h: view_h,
          bar_top: bar_top, bar_h: STATUSLINES)
    end

    # Any screen but the original's: the view across the whole of it, as many strips as fit, and a
    # bar of SMALL_BAR_H along the bottom.
    def self.fitted(width, height)
      bar_top = height - SMALL_BAR_H
      new(screen_w: width, screen_h: height, view_x: 0, view_y: 0, view_w: width - (width % STRIP_W),
          view_h: bar_top, bar_top: bar_top, bar_h: SMALL_BAR_H)
    end

    # Is this the original's screen, 320 by 200? Where it is, the pictures painted for that screen are
    # shown whole, at the original's places, and nothing drifts.
    def original_screen? = screen_w == ORIGINAL_W && screen_h == ORIGINAL_H

    # Is there a frame round the view? There is wherever the view is smaller than the screen above
    # the bar.
    def framed? = view_w < screen_w || view_h < bar_top

    # The eye line, in the middle of the view, counted from the view's top.
    def horizon = view_h / 2

    # How many strips across the view.
    def strips = view_w / STRIP_W

    # The screen's column for column +x+ of the view, which can be worked out as the game runs. A
    # view at the screen's left edge adds nothing, which keeps the sum out of the cartridge
    # altogether.
    def view_across(x) = view_x.zero? ? x : x + view_x

    # The Advance's layout, which the parts of the game laid out for one screen only still use.
    ADVANCE = fitted(240, 160)
  end
end
