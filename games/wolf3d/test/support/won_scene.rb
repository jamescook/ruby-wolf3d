# frozen_string_literal: true

module Wolf3DTest
  # The screen that says you won, booted on and left alone while it drifts over the original's layout
  # (EpisodeEnd#step_drift): the drift waits at the top-left, walks to the bottom-right, waits there
  # and walks home. test_episode_end.rb reads the screen at both ends, and films/won_screen.rb shows a
  # whole cycle of it.
  module WonScene
    # A build that can end the first episode holds its last floor, the tenth.
    SLICE = :episode_one
    SETTINGS = { screen: "won" }.freeze

    EpisodeEnd = Wolf3D::EpisodeEnd
    HOME_STEPS = EpisodeEnd::DRIFT_WAIT_STEPS

    # Halfway through the first wait at home, the top-left of the layout.
    START_FRAME = (HOME_STEPS / 2) * EpisodeEnd::DRIFT_STEP_FRAMES
    # Halfway through the wait at the far end, the bottom-right.
    END_FRAME = EpisodeEnd::DRIFT_HALF_STEPS * EpisodeEnd::DRIFT_STEP_FRAMES
    # Out, waiting, and home again.
    CYCLE_FRAMES = EpisodeEnd::DRIFT_CYCLE_FRAMES

    # Nothing is pressed: a press leaves the screen.
    def self.keys(_frame) = []
  end
end
