# frozen_string_literal: true

module Wolf3D
  class Pilot
    # A STEP SEVERAL MEN COULD SHOOT AT ONCE IS NOT TAKEN. Before each step of the way it counts the
    # living men who would have a line to the next cell. Where that is more than one, and more than
    # where it stands, it holds where it is and takes them one at a time: out sideways to a cell no
    # more than one of them can see, a shot, and back (Gunfight#fight_from_corner), at whoever it
    # sees, or else at the nearest of the men who could see the next cell. Its shots are heard, so
    # the rest come to it rather than it going to them.
    #
    # It goes on when the next cell is down to one man's line or none, or when holding has stopped
    # doing any good. Hurt below HEAL_BELOW it goes for health first, and holds again when it is back.
    #
    # Why: on the fourth floor of the hardest setting, the deaths came where the way ran into the
    # middle of a hall with men behind every pillar, three and four with a line at once, a whole life
    # gone in two seconds of standing there to shoot one of them.
    class Standoff
      # Two men with a line at once is what kills; one is a fight.
      CROWD = 2
      # Men further off than this are not counted: a guard's aim falls away with distance (T_Shoot).
      SIGHT_CELLS = 11.0
      # How far out it goes for a shot, in steps.
      PEEK_STEPS = 2
      HEAL_BELOW = 60
      # Holding this long with no man losing hit points means they are not coming; it goes on.
      QUIET_PASSES = 600
      MOST_PASSES = 3000

      # How many living men would have a line to the middle of +cell+.
      def self.exposure(cell, sight) = men_seeing(cell, sight).length

      # A SHUT DOOR HIDES WHO IS BEHIND IT, and walking into its doorway opens it with them a step
      # away, so a doorway counts every living man within BEYOND_DOOR_CELLS whatever the line says.
      # Counted by line alone, the doorway at (38,48) of the fourth floor looked empty, and four
      # lives walked into it with the corridor's men on both sides. An open door hides nobody, and
      # is counted by line like any cell: counted as shut, the clips of the men who fell in the open
      # doorway of the big room were never fetched, and a life ran out of rounds two steps from them.
      BEYOND_DOOR_CELLS = 6.0

      def self.men_seeing((x, y), sight)
        near_door = sight.door?([x, y]) && !sight.door_ajar?([x, y])
        sight.men.select do |man|
          distance = Math.hypot(man.x - x - 0.5, man.y - y - 0.5)
          next distance < BEYOND_DOOR_CELLS if near_door

          distance < SIGHT_CELLS && sight.clear_line?(x + 0.5, y + 0.5, man.x, man.y)
        end
      end

      # Is stepping into +ahead+ walking into a crowd?
      def self.crowded?(ahead, sight)
        seen = exposure(ahead, sight)
        seen >= CROWD && seen > exposure(sight.cell, sight)
      end

      attr_reader :ahead

      def initialize(ahead, sight, gunfight, supplies)
        @ahead = ahead
        @sight = sight
        @gunfight = gunfight
        @supplies = supplies
        @passes = 0
        @quiet_passes = 0
        @hit_points = men_hit_points
      end

      # Is it holding still, or is the next cell safe enough to go on?
      def over?
        return true if @passes > MOST_PASSES || @quiet_passes > QUIET_PASSES

        self.class.exposure(@ahead, @sight) < CROWD
      end

      # Hurt, it goes for health before it holds again.
      def wants_health? = @sight.health < HEAL_BELOW && !@supplies.nearest_of_kinds(%i[health]).nil?

      # The buttons for this pass.
      def hold(target)
        @passes += 1
        note_quiet
        man = target || self.class.men_seeing(@ahead, @sight).min_by { |m| @sight.distance_to_man(m) }
        return [] unless man

        # NO WAKE SHOT HERE: men called by a shot came round corners a cell away and a hit there took
        # half a life on the fourth floor (49 and 60 at 1.4 cells). A FloorPlan calls them, from spots
        # picked by hand.
        @gunfight.fight_from_corner(man.x, man.y, within: PEEK_STEPS,
                                                  avoiding: ->(cell) { self.class.exposure(cell, @sight) >= CROWD })
      end

      private

      def men_hit_points = @sight.men.sum(&:hit_points)

      def note_quiet
        now = men_hit_points
        @quiet_passes = now == @hit_points ? @quiet_passes + 1 : 0
        @hit_points = now
      end
    end
  end
end
