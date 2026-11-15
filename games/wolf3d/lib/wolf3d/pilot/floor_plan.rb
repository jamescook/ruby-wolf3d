# frozen_string_literal: true

module Wolf3D
  class Pilot
    # PLACES ON A FLOOR WITH A PLAN OF THEIR OWN, for the hardest setting, where the general play dies
    # the same way at the same spot every time. A place is a hold: a spot to stand on facing the way
    # men must come. One with no +near+ is part of the floor's opening, taken in order as the floor
    # starts; one with +near+ waits until the way is about to step within NEAR_CELLS of that cell, and
    # is taken then, before the step. Everywhere else the floor is played the general way.
    #
    # At a hold it shoots whoever comes into sight where it stands, and with nobody in sight fires a
    # round now and then (Gunfight#wake_shot), which every man in a room joined to this one hears
    # (wl_state.cpp, SightPlayer) and comes to. A hold behind a door opens the door first and backs
    # off to its spot facing it, so the men come through it one at a time, at range: fish in a
    # barrel.
    #
    # A HOLD ON A ROOM LASTS UNTIL THE ROOM IS EMPTY. +room+ is any cell of a room, by the map's own
    # room numbers (Level#area), and the hold is over only when every man who stood in that room as
    # it began is dead, or after MOST_PASSES. A room has several doors and the way can come at it
    # through any of them, so a room is listed once per door, each with its own spot, and the first
    # door reached takes the room: the others are dropped. A hold with no room is over when nobody
    # has come for QUIET_PASSES. Ending a room's hold on a quiet spell was how a life walked into a
    # doorway with the room's men still behind it.
    #
    # Plans are by the floor's name in GAMEMAPS, so a floor of another copy gets none.
    class FloorPlan
      Hold = Data.define(:spot, :faces, :door, :near, :room, :foe) do
        def initialize(spot:, faces:, door: nil, near: nil, room: nil, foe: nil) = super
      end

      # THE SHAREWARE'S FOURTH FLOOR (Wolf1 Map4), where every seed died with the general play. Read
      # off the deaths of rules-only runs, 100 health, the chain gun and 99 rounds, one life:
      #
      # - THE OPENING. The way runs from the start room east into the big room, past a pocket of three
      #   men at its south side (from 16,6 17,8 19,8), then south through door (18,9) and down the
      #   middle of a pillared hall with men behind every pillar, three and four with a line at once.
      #   So the pocket is drawn into the start room's doorway (7,3) and shot from the far end of the
      #   start room, and then the hall door is opened from the north and held from (18,5).
      # - THE BIG ROOM (room 5): one open space from x21 to x62, twelve men and eleven doors, the
      #   junction at x21-37 y29-39 where most lives ended. The way comes in at its north-west door
      #   (30,30), held from (24,30), six cells back down the hall; a detour can come in at the
      #   west door (20,37), held from (14,37).
      # - THE WEST END OF THE NORTH-WEST HALL (room 4), four men round a door inside the hall, (6,30),
      #   which the way goes through and back. Held from (12,30), six cells east of it.
      # - THE CORRIDOR (room 18), three cells wide behind door (38,48), with men along it north and
      #   south and one a step behind the door. Held from (32,48), six cells back.
      # - THE ROOM NORTH OF THE CORRIDOR (room 19), four men, entered at (40,40) from the corridor.
      #   Held from (40,44), four cells back.
      # - THE SOUTH-EAST ROOM (room 21), seven men, entered at (48,54). Held from (43,54).
      #
      # THE SHAREWARE'S THIRD FLOOR (Wolf1 Map3), played by Raider: one door. The way goes north out
      # of room 27 through door (45,53), and a guard of room 28 stands a step past it at (46,52), round
      # the corner from the doorway: neither sees the other until the player is in the doorway, a cell
      # and a half from him, where any man sees whatever way he faces (wl_state.cpp, CheckSight,
      # MINSIGHT). Walked through, it cost 18, 47, 22 and 50 on rules-only seeds and twice a life in
      # the whole game. So the door is held from (45,58), five cells back: first for room 27 itself,
      # whose men are behind the player as it faces the door and would keep a hold from starting, and
      # then for whoever comes through, the man at (46,52) among them once a round calls him.
      #
      # THE SHAREWARE'S FIRST FLOOR (Wolf1 Map1), played by Raider: one door. The way goes west out of
      # room 35 through door (15,17) into room 6, five men, two of them either side of the door at
      # (14,15) and (14,20). Walked through with full health and 52 rounds, a life took 30 and 60 at
      # a cell and a half. Held from (21,17), six cells back across room 35.
      #
      # THE SHAREWARE'S FIFTH FLOOR (Wolf1 Map5): the north-east hall, room 18, a column from y11 to y30
      # cut by door (47,16). Its north end holds men on ambush marks: (45,15) in the corner beside the
      # door facing east, and (47,12) facing the door. With them alive, holding the next door (50,13)
      # from inside the hall was a life shot from (45,15) at under two cells. So the door is opened and
      # each is met from the south at range: (45,15) from (49,17), with a line to him through the
      # door's cell, and (47,12) from (47,20) straight up through it. Then door (50,13) into room 20,
      # four SS facing it, is held from (45,13), five cells back across the hall's north end.
      PLANS = Ractor.make_shareable(
        { "Wolf1 Map5" => [Hold.new(spot: [49, 17], faces: [45, 15], door: [47, 16], near: [47, 16], foe: [45, 15]),
                           Hold.new(spot: [47, 20], faces: [47, 12], door: [47, 16], near: [47, 16], foe: [47, 12]),
                           Hold.new(spot: [45, 13], faces: [50, 13], door: [50, 13], near: [50, 13], room: [57, 13])],
          "Wolf1 Map1" => [Hold.new(spot: [21, 17], faces: [15, 17], door: [15, 17], near: [15, 17], room: [10, 17])],
          "Wolf1 Map3" => [Hold.new(spot: [45, 58], faces: [45, 53], door: [45, 53], near: [45, 53], room: [45, 56]),
                           Hold.new(spot: [45, 58], faces: [45, 53], door: [45, 53], near: [45, 53])],
          "Wolf1 Map4" => [Hold.new(spot: [2, 3], faces: [7, 3]),
                           Hold.new(spot: [18, 5], faces: [18, 9], door: [18, 9]),
                           Hold.new(spot: [12, 30], faces: [6, 30], door: [6, 30], near: [6, 30], room: [3, 30]),
                           Hold.new(spot: [24, 30], faces: [30, 30], door: [30, 30], near: [30, 30], room: [25, 35]),
                           Hold.new(spot: [14, 37], faces: [20, 37], door: [20, 37], near: [20, 37], room: [25, 35]),
                           Hold.new(spot: [32, 48], faces: [38, 48], door: [38, 48], near: [38, 48], room: [40, 45]),
                           Hold.new(spot: [40, 44], faces: [40, 40], door: [40, 40], near: [40, 40], room: [41, 35]),
                           Hold.new(spot: [43, 54], faces: [48, 54], door: [48, 54], near: [48, 54], room: [52, 55])] }
      )

      NEAR_CELLS = 1.5
      QUIET_PASSES = 300
      MOST_PASSES = 4000
      # ONE ROUND, AND ANOTHER ONLY AFTER WAKE_QUIET_PASSES with nobody in sight. One is heard by every
      # man in a room joined to this one; more call nobody new. A round every second and a half for
      # the whole of a hold spent 51 of 99 rounds on the fourth floor's big room, and the life ran dry.
      WAKE_QUIET_PASSES = 240

      # ROOMS NEVER ENTERED FOR WHAT LIES IN THEM, by the map's own room numbers (Level#area), on a
      # floor where the way does not go through them and a walk into them for a pickup is what ends
      # lives. The way itself is walked as ever; only a detour (Supplies#choose_detour) keeps out.
      #
      # THE SHAREWARE'S THIRD FLOOR (Wolf1 Map3). The way runs north to south down the long hall at
      # x38 and never goes west of it, but west of the hall lie a health at (18,47) and, in room 14 at
      # the south-west corner, four of 25 and five clips, through rooms of men in a row: room 8 (door
      # (35,50)), room 9 (door (27,50)), room 12 (door (19,50)), room 13 (door (11,50), four men),
      # and north of room 12, room 16 (door (15,46)) and room 15 (door (11,42)), with four dogs above.
      # Rules-only runs, 100 health, the chain gun and 60 rounds, one life: two seeds of eight died
      # on that walk (a hit of 62 through door (15,46) from (15,45), and a life run down to twelve
      # rounds three rooms north), and every seed that lived went there. East of the hall, a health of
      # 25 at (47,24) lies in room 33 with an SS and two guards, inside the ring of room 32 with four
      # more, and room 34 beside it holds four: with the west closed, a hurt life walked there and an
      # SS took 44 of it at under two cells.
      CLOSED_ROOMS = Ractor.make_shareable({ "Wolf1 Map3" => [8, 9, 12, 13, 14, 15, 16, 32, 33, 34] })

      # The room numbers of +level+ a detour keeps out of.
      def self.closed_rooms(level) = CLOSED_ROOMS.fetch(level.name, [])

      def self.for(level, sight, walker, gunfight)
        holds = PLANS[level.name]
        holds && new(holds, level, sight, walker, gunfight)
      end

      def initialize(holds, level, sight, walker, gunfight)
        @holds = holds.reject(&:near)
        @waiting = holds.select(&:near)
        @level = level
        @sight = sight
        @walker = walker
        @gunfight = gunfight
        start_hold if active?
      end

      # Is a hold under way?
      def active? = !@holds.empty?

      # Told each cell the way is about to step into: a place waiting for that spot begins now.
      def reach(ahead)
        place = @waiting.find { |hold| Math.hypot(hold.near[0] - ahead[0], hold.near[1] - ahead[1]) <= NEAR_CELLS }
        # A SPOT IN A ROOM WITH ITS OWN MEN ALIVE IS NO HOLD: its wake shots call them to its back. A
        # life on the fourth floor held the big room's west door from (14,37) with the four men of
        # that side room behind it, and they shot it there. Unless those men are the room held: a
        # door inside one room, as (6,30) is, has the spot and the men in the same room.
        return unless place

        spot_room = @level.area(*place.spot)
        near_spot = men_near_spot(place.spot, spot_room).reject { |man| place.foe && man_at?(man, place.foe) }
        return unless (place.room && spot_room == @level.area(*place.room)) || near_spot.empty?

        @waiting.reject! { |hold| hold == place || (place.room && hold.room == place.room) }
        @holds.unshift(place)
        start_hold
      end

      # The buttons for this pass. A man in sight is shot on the way to a hold too.
      def step(target)
        @passes += 1
        next_hold if @passes > MOST_PASSES || (@hold.room && room_cleared?) || (@hold.foe && foe_dead?)
        return [] unless active?
        return @gunfight.fight(target) if target && @stage == :walking

        case @stage
        when :opening then open_door(target)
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
        @wake_quiet_passes = 0
        @wake_owed = true
        @wake_rounds = nil
        @room_men = @hold.room ? men_in_room(@level.area(*@hold.room)) : []
        @foe_number = @hold.foe && @sight.men.find { |man| man_at?(man, @hold.foe) }&.number
      end

      # A MAN ON AN AMBUSH MARK (Level::AMBUSH) NEVER COMES WHEN CALLED: he stands until he sees the
      # player (wl_act2.cpp, FL_AMBUSH). So a hold with a +foe+, the cell he stands on, stands where it
      # has a line to him at range, faces him, fires no calling round, and is over once he is dead
      # (or was not there as it began). He does not keep its spot from being taken, though he is in
      # its room: he is what it is there for.
      FOE_CELLS = 1.5

      def man_at?(man, (x, y)) = Math.hypot(man.x - x - 0.5, man.y - y - 0.5) < FOE_CELLS

      def foe_dead? = @foe_number.nil? || @sight.men.none? { |man| man.number == @foe_number }

      # The numbers of the living men standing in room +area+ now.
      # The living men of room +area+ within SPOT_ROOM_CELLS of +spot+. A long hall is one room: on the
      # first floor a man twenty cells up the south hall kept its hold from ever starting.
      SPOT_ROOM_CELLS = 8.0

      def men_near_spot((x, y), area)
        @sight.men.select do |man|
          room_of(man.x.floor, man.y.floor) == area && Math.hypot(man.x - x - 0.5, man.y - y - 0.5) < SPOT_ROOM_CELLS
        end
      end

      # THE ROOM A MAN STANDS IN, where the map numbers his cell, or else the room of a cell beside it.
      # A man placed on the map's ambush mark (Level::AMBUSH) stands on a cell with no room number, and
      # he is still that room's: the second floor's south room has an SS and a guard on such marks.
      def room_of(x, y)
        @level.area(x, y) || FloorReport::STEPS.lazy.filter_map { |dx, dy| @level.area(x + dx, y + dy) }.first
      end

      def men_in_room(area)
        @sight.men.select { |man| room_of(man.x.floor, man.y.floor) == area }.map(&:number)
      end

      # Is a hold on a room over: every man who was in it as the hold began dead?
      def room_cleared?
        living = @sight.men.map(&:number)
        @room_men.none? { |number| living.include?(number) }
      end

      def next_hold
        @holds.shift
        start_hold if active?
      end

      # The cell a step through the door on the side the hold's spot is on, along the way the door
      # passes: a spot off to one side of the door's line, for a line to a foe, still opens it from
      # in front.
      def beside_door
        door_x, door_y = @hold.door
        spot_x, spot_y = @hold.spot
        across = [door_x, door_y + (spot_y <=> door_y)]
        along = [door_x + (spot_x <=> door_x), door_y]
        @level.floor?(*across) && across != @hold.door ? across : along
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

      # A MAN IN SIGHT AS THE DOOR OPENS IS NOT FOUGHT THERE: it backs off to the spot, shooting as it
      # goes. Standing in the doorway to shoot the man a step behind it cost 55 of a life on the
      # fourth floor's corridor door, and his fellows took the rest before it moved.
      def open_door(target)
        if target || @sight.door_ajar?(@hold.door)
          @stage = :backing
          return []
        end
        # Up into the door as it presses, as Ambush#open_door does. Pressing alone, a life on the
        # fourth floor stood beside the big room's door (30,30) for two minutes and it never opened.
        buttons = @walker.face_cell_buttons(@hold.door) + [:up]
        @sight.press_at_intervals? ? buttons + [:a] : buttons
      end

      def hold(target)
        if target
          @quiet_passes = 0
          @wake_quiet_passes = 0
          return @gunfight.fight(target)
        end
        @quiet_passes += 1
        over = if @hold.foe then foe_dead?
               elsif @hold.room then room_cleared?
               else @quiet_passes > QUIET_PASSES
               end
        return next_hold.then { [] } if over

        # A door shuts by itself a few seconds after it opens (wl_act1.cpp, DoorOpen), and a man on an
        # ambush mark never opens it: the line to him is only there while it is open, so it is opened
        # again.
        if @hold.foe && @hold.door && !@sight.door_ajar?(@hold.door)
          @stage = :walking
          return []
        end

        @walker.face_cell_buttons(@hold.faces) + (@hold.foe ? [] : wake_buttons)
      end

      # A round is owed as the hold begins (#start_hold) and after every WAKE_QUIET_PASSES with nobody
      # in sight; it is paid once the rounds have gone down by one.
      def wake_buttons
        @wake_quiet_passes += 1
        if @wake_quiet_passes > WAKE_QUIET_PASSES
          @wake_owed = true
          @wake_quiet_passes = 0
        end
        return [] unless @wake_owed

        @wake_rounds ||= @sight.ammo
        if @sight.ammo < @wake_rounds
          @wake_owed = false
          @wake_rounds = nil
          return []
        end
        @gunfight.wake_shot
      end
    end
  end
end
