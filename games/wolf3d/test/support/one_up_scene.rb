# frozen_string_literal: true

module Wolf3DTest
  # WALKING ONTO A ONE-UP on the eighth floor of the shareware, from three cells west of it: the
  # moment films/one_up.rb shows. The status bar's health, lives and rounds all go up at once, the
  # rounds by twenty-five (wl_agent.cpp, GetBonus, bo_fullheal). test_pickups.rb asserts the same
  # pickup over a floor of its own.
  module OneUpScene
    STILL_FRAMES = 20
    WALK_FRAMES = 100
    CARTRIDGE_SLICE = :floor_one
    CARTRIDGE_SETTINGS = { from: 7, start: "51,13,east", screen: "playing" }.freeze

    def self.run_ends = STILL_FRAMES + WALK_FRAMES

    # The buttons down on +frame+, counted from one.
    def self.keys(frame)
      return nil if frame <= STILL_FRAMES
      return [:up] if frame <= run_ends

      nil
    end
  end
end
