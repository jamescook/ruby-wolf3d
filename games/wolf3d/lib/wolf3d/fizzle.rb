# frozen_string_literal: true

module Wolf3D
  # THE VIEW DOTTING OVER TO ONE COLOUR, a pixel at a time and in no order you can see. It is how the
  # original gets from one picture to the next, and here it is the red of a death and the blank
  # before "Let's see that again!".
  #
  # WHY IT IS NOT A SHIFT REGISTER. The original scatters with a maximum-length linear feedback
  # shift register, which visits every pixel exactly once with nothing to remember — a shift, a
  # test and an exclusive-or per pixel. This framework has no bitwise operators at all (the IR
  # knows + - * / % and the comparisons, and nothing else), so that is not expressible, and
  # adding one is a new IR operator with a conformance fixture, a cost weight and two backends
  # behind it — far more than this needs.
  #
  # What replaces it does the same job with the arithmetic that IS here. Step a number by
  # multiplying it, modulo a prime just above the number of pixels: `n = n * STEP % MODULUS`.
  # With STEP a primitive root, that visits every value from 1 to MODULUS-1 exactly once before
  # it comes back round, which is the same guarantee the shift register gives — every pixel
  # once, nothing remembered but the current number. It is two instructions rather than three,
  # and the six values that overshoot the last pixel fall off the bottom of the view and are
  # clipped, so nothing has to test for them.
  #
  # AND WHY EVERY DOT IS DRAWN TWICE. This game draws on a tear-free screen, which keeps two
  # pictures and shows them in turn — so a frame's drawing lands on one of them and the next
  # frame's on the other. A program that repaints everything every frame never notices. This one
  # ADDS to what is already there, so drawn once, each page would get half the dots and the
  # screen would flicker between two half-finished pictures.
  #
  # `redraw_on_change` IS THE FRAMEWORK'S ANSWER TO THAT and does not fit here. It paints the same
  # picture again on the next frame, which suits a figure that changed and is then left alone —
  # the status bar, the GAME OVER words. A fizzle draws DIFFERENT dots every frame, so painting
  # it again a frame later draws the next batch rather than this one twice.
  #
  # So there are two walkers stepping the same sequence, one a frame behind the other. Every dot
  # is drawn on two consecutive frames, which is one of each page, and neither walker has to
  # know anything about the other or about which page it is on.
  #
  # WHAT THIS CANNOT DO is dot over to a PICTURE. The dots are one flat colour, and nothing the
  # framework offers reads a pixel of one picture to put it on another.
  class Fizzle
    game_variables :lead, :lag, :lead_done, :lag_done, :spot, saved: false

    # ### The area it dots over
    #
    # The original fizzles over the view when you die (wolf4sdl: wl_game.cpp, Died, over viewscreenx,
    # viewscreeny, viewwidth and viewheight), and over the whole screen above the bar before the death
    # cam's words (wl_act2.cpp, A_StartDeathCam). On the Advance the two are the same 240 by 128.
    #
    # THE STEP AND THE PRIME are worked out for the area's number of pixels. The prime is the first
    # above it, so a few of its values name a spot past the last pixel; see #scatter for where those
    # go. The step is the first primitive root from half the prime up. What the two promise, that
    # stepping from 1 reaches every value below the prime exactly once, is checked by a test that
    # walks the whole sequence, which needs no number theory to read.
    Area = Data.define(:x, :y, :across, :down, :modulus, :step) do
      def self.of(x:, y:, across:, down:)
        modulus = across * down + 1
        modulus += 1 until prime?(modulus)
        step = (modulus - 1) / 2
        step += 1 until primitive_root?(step, modulus)
        new(x: x, y: y, across: across, down: down, modulus: modulus, step: step)
      end

      # The view, where a death fizzles.
      def self.view(screen) = of(x: screen.view_x, y: screen.view_y, across: screen.view_w, down: screen.view_h)

      # ...and the whole screen above the bar, where the death cam's does.
      def self.above_bar(screen) = of(x: 0, y: 0, across: screen.screen_w, down: screen.bar_top)

      def self.prime?(number) = (2..Integer.sqrt(number)).none? { |d| (number % d).zero? }

      # Whether +step+ goes round every value below +modulus+: it does when no power of it that
      # divides the cycle by a prime factor of it comes back to 1.
      def self.primitive_root?(step, modulus)
        prime_factors(modulus - 1).all? { |factor| step.pow((modulus - 1) / factor, modulus) != 1 }
      end

      def self.prime_factors(number)
        (2..Integer.sqrt(number)).each_with_object([]) do |d, found|
          next unless (number % d).zero?

          found << d
          number /= d while (number % d).zero?
        end.then { |found| number > 1 ? found + [number] : found }
      end

      def pixels = across * down

      # How many dots go on in a pass, so the whole area takes FRAMES passes.
      def per_frame = ((modulus - 1) / FRAMES) + 1
    end

    # How long a fizzle takes: one second, which is what the original spends on it (70 frames
    # of its 70 a second, so sixty of this console's). See the note at PER_FRAME.
    FRAMES = 60

    # The Advance's view, which its tests read.
    ADVANCE = Area.view(ScreenLayout::ADVANCE)
    ACROSS = ADVANCE.across
    DOWN = ADVANCE.down
    PIXELS = ADVANCE.pixels
    MODULUS = ADVANCE.modulus
    STEP = ADVANCE.step

    # COUNTED IN PASSES OF THE GAME LOOP rather than in frames, unlike everything else the game
    # moves by, and on purpose. Drawing belongs to the pass — which page it lands on is decided
    # by the pass, and the whole two-walker arrangement above rests on that. Putting it on the
    # clock would mean a late pass drew two or three batches at once, which is more drawing,
    # which makes the pass later still. So a game that cannot keep up takes a little longer over
    # it instead, which is the safe way round.
    PER_FRAME = ADVANCE.per_frame

    # +colour+ goes in here because a drawing verb has to be told its colour while the cartridge is
    # built, so a second colour is a second one of these. Each keeps variables of its own.
    def initialize(build:, colour:, area: :view)
      @b = build
      @colour = colour
      screen = ScreenLayout.of(build)
      @area = area == :view ? Area.view(screen) : Area.above_bar(screen)
      @lead = 1
      @lag = 1
      @lead_done = 0
      @lag_done = 0
      @spot = 0
    end

    # BACK TO THE BEGINNING. They start at 1 because nought is the one number a step like theirs can
    # never leave.
    def start_again
      @lead = 1
      @lag = 1
      @lead_done = 0
      @lag_done = 0
    end

    # Has every dot gone on to both pictures?
    def finished = @lag_done >= @area.modulus - 1

    # One pass of it.
    def scatter_dots
      if @lead_done < @area.modulus - 1
        scatter(:lead)
        @lead_done += @area.per_frame
      end
      # ...and last frame's dots again, onto the page that missed them.
      if @lead_done > @area.per_frame
        scatter(:lag)
        @lag_done += @area.per_frame
      end
    end

    private

    # A place in the area, on the screen. An area at the screen's edge adds nothing.
    def shifted(place, edge) = edge.zero? ? place : place + edge

    # HOW THE FEW OVERSHOOTS ARE KEPT OUT OF THE STATUS BAR. The prime is a few above the number
    # of pixels, so those values name a spot one row below the area — and `inside` clips
    # them for nothing, on both backends: `draw_rect_at` is a run-time position, the one kind
    # `inside` could not clip until the framework learned to hold it to the area (it used to
    # wrap onto the next row on the console instead of stopping, a framework bug that lived here
    # as a worked-around comment for a while).
    #
    # +which+ is :lead or :lag, settled while the cartridge is built, so each call steps one
    # walker and the other is not in its code at all.
    def scatter(which)
      a = @area
      @b.inside(a.x, a.y, a.across, a.down) do
        @b.repeat(a.per_frame) do
          if which == :lead
            @lead = (@lead * a.step) % a.modulus
            @spot = @lead - 1
          else
            @lag = (@lag * a.step) % a.modulus
            @spot = @lag - 1
          end
          @b.draw_rect_at shifted(@spot % a.across, a.x), shifted(@spot / a.across, a.y), 1, 1, @colour
        end
      end
    end
  end
end
