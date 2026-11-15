# frozen_string_literal: true

module Wolf3D
  class Pilot
    class Strategy
      # THE PLAN FOR THE HARDEST SETTING, where a guard's shot at close range takes up to half a life
      # and a death starts the floor over with the pistol and eight rounds.
      #
      # IT NEVER STANDS IN THE OPEN TO SHOOT AND NEVER RUNS PAST. Every man is fought hit-and-run:
      # out sideways to a shot, the gun already turned on him behind cover, and back
      # (Gunfight#fight_from_corner). A step several men could shoot at is not taken; it holds short
      # of it and draws them out one at a time (Standoff). A boss has more hit points than peeking
      # from a corner leaves bullets for, so it is held at range and circled (BossFight#kite).
      class Guerrilla < Strategy
        def choose_tactic(target, holding_door:, standing_off: false)
          return :kite_boss if @boss_fight.awake?
          return :hold_door if holding_door
          return :standoff if standing_off

          hunt_or_travel(target)
        end

        def stand_off? = true

        def floor_plan? = true

        # A DOOR WITH TWO MEN BEHIND IT IS HELD, whatever the gun: opened, backed off from, and its men
        # shot as they come through one at a time, rather than walked into.
        def hold_door?(door) = Ambush.worth_holding?(door, @sight, @level, least_men: 2, least_gun: Weapons::PISTOL)
      end
    end
  end
end
