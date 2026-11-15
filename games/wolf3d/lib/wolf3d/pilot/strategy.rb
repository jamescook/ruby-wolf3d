# frozen_string_literal: true

module Wolf3D
  class Pilot
    # HOW IT PLAYS ON ONE SETTING. Each pass the floor's parts have read the game and settled who the
    # man to deal with is; a strategy says which of FloorPlay::TACTICS to use about him, and which
    # doors are worth holding. FloorPlay carries the tactic out. One strategy is made for each life
    # on a floor, from the class Strategy.for picks by difficulty and floor.
    #
    # This class is what every setting shares. A setting's own plan is a subclass in strategy/.
    class Strategy
      # The hardest setting's first floors keep the plan that cleared them (Raider); Guerrilla's
      # holds and stand-offs are for the fourth floor on.
      RAIDER_FLOORS = (1..3)

      # The class for a row of the difficulty screen, on floor +floor_number+ counted from one.
      def self.for(difficulty, floor_number:)
        return Steady unless difficulty == HARDEST_DIFFICULTY

        RAIDER_FLOORS.cover?(floor_number) ? Raider : Guerrilla
      end

      def initialize(level:, sight:, gunfight:, boss_fight:)
        @level = level
        @sight = sight
        @gunfight = gunfight
        @boss_fight = boss_fight
      end

      # One of FloorPlay::TACTICS for this pass. +target+ is Gunfight#target, +holding_door+ says an
      # Ambush is under way, and +standing_off+ that a Standoff is.
      def choose_tactic(target, holding_door:, standing_off: false) = raise NotImplementedError

      # Is +door+, the next step of the way, worth stopping at to shoot whoever comes through?
      def hold_door?(door) = Ambush.worth_holding?(door, @sight, @level)

      # Does it stop short of a step several men could shoot at (Standoff)?
      def stand_off? = false

      # Does it play a floor's own plan (FloorPlan), where the floor has one?
      def floor_plan? = false

      private

      # Out of sight of a man it was fighting, it goes back for him; with no man about, it walks.
      def hunt_or_travel(target)
        return :hunt if target.nil? && @gunfight.last_seen
        return :travel unless target && @gunfight.reacted_to?(target)

        @sight.ammo.zero? ? :fight_in_open : :fight_from_cover
      end
    end
  end
end

require_relative "strategy/steady"
require_relative "strategy/guerrilla"
require_relative "strategy/raider"
