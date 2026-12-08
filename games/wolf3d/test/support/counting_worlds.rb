# frozen_string_literal: true

module Wolf3DTest
  # THE SECOND WORLD, beside the real view, for what test_playthrough.rb asks. Each step appends
  # its number, one to five, to the trail: another life that ran steps two and four and nothing
  # else reads 24.
  #
  # IN A FILE OF THEIR OWN, LOADED AS A GAME'S ARE, because these two run as the game plays and a
  # method in a test file is not read as game code.
  class StepCountingWorld
    STEPS = %i[reset_game reset_player select_floor place_player reset_floor].freeze

    def initialize(build)
      @trail = build.var :trail, 0
    end

    def reset_game = step(:reset_game)
    def reset_player = step(:reset_player)
    def select_floor = step(:select_floor)
    def place_player = step(:place_player)
    def reset_floor = step(:reset_floor)

    # Every floor held is one the copy has, as in any trimmed build.
    def holds_floor?(_slot) = true

    private

    def step(name)
      @trail = (@trail * 10) + STEPS.index(name) + 1
    end
  end

  # THE REST OF THE GAME, as far as a death reaches it, for test_lives.rb. Putting the floor back is
  # stood in for by a counter, because what it really does belongs to the view and is tested against
  # the real thing there — all this needs of it is that it is asked for. A new game puts the goes
  # back, which is the one step that is Lives' own.
  class RestartCountingWorld
    attr_writer :lives

    # The counter is the world's own, so the count it keeps is the one a test reads as :restarts.
    def initialize(build:, dying:)
      @restarts = build.var :restarts, 0
      @dying = dying
    end

    def reset_game = @lives.start_again
    def reset_player = nil
    def select_floor = nil
    def place_player = nil
    def holds_floor?(_slot) = true

    def reset_floor
      @restarts += 1
      @dying.start_again
    end
  end
end

module Wolf3DTest
  # THE VIEW, as far as the screen at the bottom of the lift reads it, for test_end_of_floor.rb:
  # what the floor held to find and which lever called the lift. Each is a game variable of its
  # own, as the view's are, so the screen reads it as the game plays.
  class FloorTotalsView
    attr_reader :kill_total, :secret_total, :treasure_total, :lift_secret

    def initialize(build:, kill:, secret:, treasure:)
      @kill_total = build.var :kill_total, kill
      @secret_total = build.var :secret_total, secret
      @treasure_total = build.var :treasure_total, treasure
      @lift_secret = build.var :lift_secret, 0
    end

    # A view with no frame round it has none to paint again (FirstPerson#repaint_border).
    def repaint_border
    end
  end
end
