# frozen_string_literal: true

module Wolf3D
  class Pilot
    # A FLOOR'S OWN OPENING, for a floor where the general play dies the same way every time. A plan
    # is a list of holds, each a spot to stand on facing a way men must come, taken in order before
    # the floor is played as usual. At a hold it shoots whoever comes into sight where it stands,
    # and with nobody in sight fires a round now and then, which every man in a room joined to this
    # one hears (wl_act2.cpp, MadeNoise) and comes to. A hold behind a door opens the door first and
    # backs off to its spot, so the men come through it one at a time. A hold is over when nobody
    # has come for QUIET_PASSES.
    #
    # Plans are by the floor's name in GAMEMAPS, so a floor of another copy gets none.
    class FloorPlan
      Hold = Data.define(:spot, :faces, :door)

      # THE SHAREWARE'S FOURTH FLOOR (Wolf1 Map4). The way runs from the start room east into the big
      # room, past a pocket of three men at its south side (from 16,6 17,8 19,8), then south through
      # door (18,9) and down the middle of a pillared hall with men behind every pillar. Played the
      # usual way, the hall killed a full-health player with the chain gun in seconds, three and four
      # men with a line at once. So: the pocket is drawn into the start room's doorway (7,3) and shot
      # from the far end of the start room, at range; then the hall door is opened from the north
      # and held from three cells back, the hall's men shot as they come through it.
      PLANS = Ractor.make_shareable(
        { "Wolf1 Map4" => [Hold.new(spot: [2, 3], faces: [7, 3], door: nil),
                           Hold.new(spot: [18, 5], faces: [18, 9], door: [18, 9])] }
      )

      QUIET_PASSES = 300
      MOST_PASSES = 4000
      # A round every WAKE_EVERY_PASSES, given WAKE_PASSES to step to the pistol and fire.
      WAKE_EVERY_PASSES = 90
      WAKE_PASSES = 20

      def self.for(level, sight, walker, gunfight)
        holds = PLANS[level.name]
        holds && new(holds, sight, walker, gunfight)
      end

      def initialize(holds, sight, walker, gunfight)
        @holds = holds.dup
        @sight = sight
        @walker = walker
        @gunfight = gunfight
        start_hold
      end

      def over? = @holds.empty?

      # The buttons for this pass. A man in sight is shot on the way to a hold too.
      def step(target)
        @passes += 1
        next_hold if @passes > MOST_PASSES
        return [] if over?
        return @gunfight.fight(target) if target && !%i[holding backing].include?(@stage)

        case @stage
        when :opening then open_door
        when :walking then walk_to(@hold.door ? beside_door : @hold.spot, arrive_as: @hold.door ? :opening : :holding)
        when :backing then back_to_spot(target)
        else hold(target)
        end
      end

      private

      def start_hold
        @hold = @holds.first
        @stage = :walking
        @passes = 0
        @quiet_passes = 0
      end

      def next_hold
        @holds.shift
        start_hold unless over?
      end

      # The cell on this side of the door, the side the hold's spot is on.
      def beside_door
        door_x, door_y = @hold.door
        spot_x, spot_y = @hold.spot
        [door_x + (spot_x <=> door_x), door_y + (spot_y <=> door_y)]
      end

      def walk_to(cell, arrive_as:)
        if @sight.cell == cell
          @stage = arrive_as
          return []
        end
        @walker.follow_path_to(cell)
      end

      # FROM THE OPENED DOOR BACK TO THE SPOT FACING IT, stepping backwards, and shooting whoever comes
      # into the doorway on the way.
      def back_to_spot(target)
        if @sight.cell == @hold.spot
          @stage = :holding
          return []
        end
        way = @walker.path_to(@hold.spot)
        return [] unless way && way[1]

        buttons = @walker.face_cell_buttons(@hold.door) + @walker.step_buttons(way[1])
        target && @sight.in_aim?(target) && @sight.trigger_down? ? buttons + [:b] : buttons
      end

      def open_door
        if @sight.door_ajar?(@hold.door)
          @stage = :backing
          return []
        end
        buttons = @walker.face_cell_buttons(@hold.door)
        @sight.press_at_intervals? ? buttons + [:a] : buttons
      end

      def hold(target)
        if target
          @quiet_passes = 0
          return @gunfight.fight(target)
        end
        @quiet_passes += 1
        return next_hold.then { [] } if @quiet_passes > QUIET_PASSES

        buttons = @walker.face_cell_buttons(@hold.faces)
        (@passes % WAKE_EVERY_PASSES) < WAKE_PASSES ? buttons + @gunfight.wake_shot : buttons
      end
    end
  end
end
