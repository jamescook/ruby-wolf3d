# frozen_string_literal: true

# THE SHAREWARE PLAYED BY Wolf3D::Pilot, as a script for `vblank play`. tools/play_shareware.rb is
# the way to run it, and says which copy to read. WOLF3D_PILOT_FLOORS stops it after that many floors,
# and WOLF3D_PILOT_DIFFICULTY picks the row of the difficulty screen, counted from nought.
# WOLF3D_PILOT_RUN_LOG names a file for Wolf3D::Pilot::RunLog, and WOLF3D_PILOT_SEED goes on its
# first line. WOLF3D_PILOT_FIRST_FLOOR is the map the cartridge starts on, counted from nought, for a
# cartridge built to start later; WOLF3D_PILOT_ONE_LIFE ends the run at the first death.

#
# It does not require the game. `vblank play` loads this file first and the game file after, and a
# game already loaded would not declare itself to it. So the Pilot is made at the first frame, when
# the game is there.

frames_for_a_floor = 120_000
frames_on_the_scores = 300
frames_for_a_screen_to_show = 120
floors_before_the_last = 8
stop_after = ENV.fetch("WOLF3D_PILOT_FLOORS", nil)&.to_i
plays_to_the_end = stop_after.nil? || stop_after > floors_before_the_last
floors_played = (1..floors_before_the_last).select { |floor| plays_to_the_end || floor <= stop_after }
run_log_path = ENV.fetch("WOLF3D_PILOT_RUN_LOG", nil)
pilot = nil
pilot_buttons = lambda do |game|
  pilot ||= begin
    run_log = (Wolf3D::Pilot::RunLog.new(File.open(run_log_path, "w"), about: { seed: ENV.fetch("WOLF3D_PILOT_SEED", nil) }) if run_log_path)
    Wolf3D::Pilot.new(Wolf3D.maps, difficulty: ENV.fetch("WOLF3D_PILOT_DIFFICULTY", "0").to_i, run_log: run_log,
                                   first_floor: ENV.fetch("WOLF3D_PILOT_FIRST_FLOOR", "0").to_i,
                                   one_life: ENV.key?("WOLF3D_PILOT_ONE_LIFE"))
  end
  pilot.buttons_for(game)
end

VBlank.playthrough "the shareware" do
  floors_played.each do |floor|
    steer("finish floor #{floor}", within: frames_for_a_floor) do |game|
      next :done if game.var(:floor) >= floor

      pilot_buttons.call(game)
    end
    moment :"floor_#{floor}_done"
  end
  if plays_to_the_end
    steer("reach the winning screen", within: frames_for_a_floor, &pilot_buttons)
    moment :won
    wait frames: frames_for_a_screen_to_show
    moment :summary
    steer("read the summary", within: frames_for_a_floor) do |game|
      next :done if game.var(:menus_screen) == Wolf3D::Menus::ARTICLE

      pilot.ending_buttons(game)
    end
    wait frames: frames_for_a_screen_to_show
    moment :article
    # This step goes on through the screen for a name, when the run has earned a row on the table.
    steer("read the article", within: frames_for_a_floor) { |game| pilot.ending_buttons(game) }
    wait frames: frames_on_the_scores
    moment :scores
  end
end
