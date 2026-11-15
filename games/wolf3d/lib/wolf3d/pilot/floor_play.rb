# frozen_string_literal: true

module Wolf3D
  class Pilot
    # ONE LIFE ON ONE FLOOR. Made new when a floor starts and when a death puts one back as it was,
    # so all it remembers is true of this go at this floor, and everything goes when it goes. Each
    # pass its parts read the game, its Strategy picks a tactic, and it carries the tactic out.
    class FloorPlay
      LEVER_WALL_CODE = Elevator::SWITCH

      # +strategy+ is the Strategy subclass for the setting being played.
      def initialize(level:, report:, scenery:, strategy:)
        @level = level
        @route = report.route
        @way_points = @route.cells.select { |x, y| level.key_at(x, y) } + [@route.cells.last]
        @ambushed = {}
        @stood_off = {}
        @sight = Sight.new(level, report.doors)
        @walker = Walker.new(level, scenery, @sight, before_step: method(:ambush_if_crowded))
        @supplies = Supplies.new(scenery, @sight, @walker)
        @gunfight = Gunfight.new(@sight, @walker)
        @boss_fight = BossFight.new(@sight, @walker, @gunfight, @supplies)
        @secret_plan = SecretPlan.new(report, @route, @sight, @walker, @supplies)
        @strategy = strategy.new(level: level, sight: @sight, gunfight: @gunfight, boss_fight: @boss_fight)
        @plan = FloorPlan.for(level, @sight, @walker, @gunfight) if @strategy.floor_plan?
        @closed_rooms = @strategy.floor_plan? ? FloorPlan.closed_rooms(level) : []
      end

      # BADLY HURT, IT STOPS GOING ON and walks for health, fighting back only at whoever it sees. A
      # life spent pressing on at a fifth of its health ends at the next man, and a death starts the
      # floor over with the pistol.
      HEAL_BELOW = 50

      # What it chose to do on the last pass, one of TACTICS. The run log reads it.
      attr_reader :tactic

      # Every man's hit points added up, which the watchdog reads (Pilot#watch_for_stuck).
      def men_hit_points = @sight.men.sum(&:hit_points)

      # Every tactic a strategy can choose, and what each is:
      #   boss_fight        the boss, from beside a corner
      #   kite_boss         the boss, held at range and circled
      #   hold_door         an Ambush under way
      #   clear_way         stand and shoot a man in the way
      #   run_past          walk on, shooting whoever happens to be in front
      #   hunt              back out to where a man it was fighting was last seen
      #   travel            walk on
      #   fight_in_open     stand and shoot, walking at him with no rounds
      #   fight_from_cover  out sideways to shoot, back in when hurt
      #   standoff          short of a step several men could shoot at, drawing them out (Standoff)
      #   plan              the floor's own opening (FloorPlan)
      #   heal              badly hurt: to the nearest health by a safe way, fighting back only
      #   scavenge          short of rounds: to the nearest rounds by a safe way, fighting back only
      TACTICS = %i[boss_fight kite_boss hold_door clear_way run_past hunt travel fight_in_open fight_from_cover
                   standoff plan heal scavenge].freeze

      def choose_buttons(game, pass:)
        @sight.read(game, pass: pass)
        @boss_fight.note(@sight.guards)
        @gunfight.update
        @boss_fight.update
        target = @gunfight.target
        buttons = play(target)
        # A man in sight is met with the best gun, whatever a wake shot left in hand.
        target ? buttons + @gunfight.best_gun_buttons : buttons
      end

      private

      def play(target)
        @tactic_before = @tactic
        fetch = safe_walk_goal
        if fetch
          @tactic = fetch
          buttons = walk_safely(target, fetch)
          return buttons if buttons
        end
        if @plan&.active?
          @tactic = :plan
          return @plan.step(target)
        end
        @standoff = nil if @standoff&.over?
        standing_off = !@standoff.nil? && !@standoff.wants_health?
        @tactic = @strategy.choose_tactic(target, holding_door: !@ambush.nil?, standing_off: standing_off)
        case @tactic
        when :boss_fight then @boss_fight.fight_from_corner
        when :kite_boss then @boss_fight.kite
        when :hold_door then hold_door(target)
        when :standoff then @standoff.hold(target)
        when :clear_way, :fight_in_open then @gunfight.fight(target)
        when :run_past then travel_firing_at(target)
        when :hunt then @gunfight.fight_from_corner(*@gunfight.last_seen)
        when :travel then travel
        else @gunfight.fight_from_corner(target.x, target.y)
        end
      end

      # SHORT OF HEALTH OR ROUNDS IT FETCHES THEM FIRST, before any plan or fight it would start: below
      # HEAL_BELOW health, the nearest health; below ROUNDS_LOW rounds, the nearest rounds lying anywhere,
      # a clip or what a man dropped. A life on the fourth floor ran its chain gun dry, walked on to the
      # corridor door with the knife, and died there a cell from the men.
      ROUNDS_LOW = 20

      #
      # THE KNIFE IS THE LAST RESORT, on every strategy: with no rounds at all it fetches the nearest
      # rounds by the same safe walk, and goes at a man with the knife only when there are none to
      # fetch, when the walk gives up, or when a man is in sight and no rounds lie within a few
      # steps (#fight_while_fetching). The first floor starts with eight rounds and a pistol, and a
      # life that spent them before reaching a clip has nothing else.
      #
      # Which of :heal and :scavenge it needs, or nil. Not while a boss is up, nor while it rests from
      # a walk it gave up (SAFE_WALK_GIVE_UP_PASSES).
      def safe_walk_goal
        return nil if @boss_fight.awake?
        if @safe_walk_rest.to_i.positive?
          @safe_walk_rest -= 1
          return nil
        end
        return :heal if @strategy.stand_off? && @sight.health < HEAL_BELOW && @supplies.nearest_of_kinds(%i[health])
        return :scavenge if short_of_rounds? && @supplies.nearest_rounds

        nil
      end

      def short_of_rounds? = @sight.ammo.zero? || (@strategy.stand_off? && @sight.ammo < ROUNDS_LOW)

      # How far it walks for health or rounds by a safe way.
      SAFE_WALK_STEPS = 80

      # BY A WAY NO LIVING MAN HAS A LINE TO, and with its back to nobody: it keeps the gun on where it
      # last saw a man and steps backwards or sideways (Walker#step_buttons), shooting him if he shows.
      # With no such way it stays in cover, the gun on that spot. Walking for health with its back
      # turned, through the room it was hurt in, is how the fourth floor's lives ended.
      #
      # A ROOM WITH A LIVING MAN IN IT IS NEVER CROSSED, by the map's own room numbers (Level#area);
      # only the room it stands in is. The line counts cannot see a man round a corner of the next
      # room, and two lives on the fourth floor walked out of a fight for health into the room of seven
      # men west of the big room, and ended there.
      #
      # WAITING FOR A SAFE WAY HAS AN END. After SAFE_WALK_ONE_MAN_PASSES a way only one man can see
      # will do, a fight it can take. After SAFE_WALK_GIVE_UP_PASSES with no way at all it gives up and
      # plays on the general way for SAFE_WALK_REST_PASSES, which draws men out and opens a way: two
      # lives waited in cover for two minutes for men who never came.
      SAFE_WALK_ONE_MAN_PASSES = 300
      SAFE_WALK_GIVE_UP_PASSES = 1800
      SAFE_WALK_REST_PASSES = 900

      # The buttons for a pass of the walk to +goal+ (:heal or :scavenge), or nil when it gives up.
      def walk_safely(target, goal)
        @safe_walk_waiting = 0 unless @tactic_before == goal
        return fight_while_fetching(target, goal) if target

        @safe_walk_waiting += 1
        if @safe_walk_waiting > SAFE_WALK_GIVE_UP_PASSES
          @safe_walk_rest = SAFE_WALK_REST_PASSES
          return nil
        end
        wanted = goal == :heal ? [@supplies.nearest_of_kinds(%i[health])] : @supplies.rounds_cells
        step = safe_first_step(wanted)
        threat = @gunfight.last_seen
        facing = threat ? @sight.turn_buttons(@sight.view_error_to(*threat), Walker::WALK_AIM_VIEW_UNITS) : []
        return facing unless step
        return @walker.face_cell_buttons(step) + @walker.step_or_open_buttons(step) unless threat

        facing + @walker.step_or_open_buttons(step)
      end

      # A CLIP A FEW STEPS OFF IS PICKED UP UNDER FIRE: the gun stays on the man and it strafes or backs
      # onto the clip (Walker#step_buttons turns nothing), so a room of men is not a reason to go
      # without the rounds lying in it. Only by steps no more men can see than where it stands
      # (Standoff.exposure), and never through a shut door. Otherwise it fights from cover.
      GRAB_UNDER_FIRE_STEPS = 4
      # Never inside two cells of him, where his hit is 0-63 and not 0-31 (Gunfight::KEEP_AWAY_CELLS).
      GRAB_NEAREST_CELLS = 2

      # With no rounds and none a few steps off, nil: peeking round a corner with an empty gun does
      # nothing, so the strategy has him, with the knife.
      def fight_while_fetching(target, goal)
        step = grab_step(target) if goal == :scavenge
        return @gunfight.aim_and_fire(target) + @walker.step_or_open_buttons(step) if step
        return nil if @sight.ammo.zero?

        @gunfight.fight_from_corner(target.x, target.y)
      end

      def grab_step(target)
        wanted = @supplies.rounds_cells
        exposed = [Standoff.exposure(@sight.cell, @sight), 1].max
        worse = lambda do |cell|
          next false if wanted.include?(cell)

          (@sight.door?(cell) && !@sight.door_ajar?(cell)) || Standoff.exposure(cell, @sight) > exposed ||
            Gunfight.cells_apart(cell, target.x, target.y) < GRAB_NEAREST_CELLS
        end
        @walker.first_step_towards_nearest(within: GRAB_UNDER_FIRE_STEPS, avoiding: worse) { |cell| wanted.include?(cell) }
      end

      # The first step of a safe way to the nearest of +wanted+ cells, or nil.
      def safe_first_step(wanted)
        most_seeing = @safe_walk_waiting > SAFE_WALK_ONE_MAN_PASSES ? 2 : 1
        manned = manned_rooms
        unsafe = lambda do |cell|
          next false if wanted.include?(cell)
          # A doorway with anybody behind it is never walked through: it opens on them.
          next Standoff.exposure(cell, @sight) >= 1 if @sight.door?(cell)

          manned.include?(@level.area(*cell)) || Standoff.exposure(cell, @sight) >= most_seeing
        end
        @walker.first_step_towards_nearest(within: SAFE_WALK_STEPS, avoiding: unsafe) { |cell| wanted.include?(cell) }
      end

      # A DETOUR NEVER CROSSES A ROOM WITH A LIVING MAN IN IT, on the hardest setting, as the safe walk
      # does not (#walk_safely): a life on the fourth floor gave up waiting for a safe way to health, and
      # its ordinary detour to the nearest took it through the room of seven men west of the big room.
      # Nor a room the floor's own plan closes (FloorPlan.closed_rooms), on any strategy that plays
      # the floor's plan.
      def detour_avoiding
        avoided = @closed_rooms
        avoided += manned_rooms if @strategy.stand_off?
        return nil if avoided.empty?

        ->(cell) { avoided.include?(@level.area(*cell)) }
      end

      # The rooms other than its own with a living man in them.
      def manned_rooms
        rooms = @sight.men.map { |man| @level.area(man.x.floor, man.y.floor) }.uniq
        rooms - [@level.area(*@sight.cell)]
      end

      # Whoever happens to stand in front of a running gun gets shot, at no cost in time.
      def travel_firing_at(target)
        buttons = travel
        return buttons unless target && @sight.ammo > Gunfight::KEEP_ROUNDS

        @sight.in_aim?(target) && @sight.trigger_down? ? buttons + [:b] : buttons
      end

      # Before each step of the way: a crowded room behind a door is ambushed at the door, and a step
      # several men could shoot at is not taken (Standoff), where the strategy says to.
      def ambush_if_crowded(ahead)
        # A place of the floor's own plan comes first (FloorPlan).
        @plan&.reach(ahead)
        return if @plan&.active?

        if @level.door?(*ahead) && !@ambushed[ahead] && @strategy.hold_door?(ahead)
          @ambush = Ambush.new(ahead, @sight, @walker, @gunfight)
        elsif @standoff.nil? && !@stood_off[ahead] && @strategy.stand_off? && Standoff.crowded?(ahead, @sight)
          @standoff = Standoff.new(ahead, @sight, @gunfight, @supplies)
          # One hold a step: a hold that gave up is not begun again there.
          @stood_off[ahead] = true
        end
      end

      def hold_door(target)
        buttons = @ambush.hold(target)
        return buttons if buttons

        @ambushed[@ambush.door] = true
        @ambush = nil
        @walker.forget_path
        travel
      end

      def travel
        drop_reached_way_points
        goal = choose_goal
        return @secret_plan.push_wall if goal == :push_wall
        return pull_lever if goal == :lever

        @walker.follow_path_to(goal)
      end

      # With the boss dead the floor has nothing left to survive, so it takes his key and leaves.
      def choose_goal
        return way_point if @boss_fight.dead?

        @secret_plan.update
        @secret_plan.goal || @supplies.choose_detour(leaving: @way_points.length == 1, avoiding: detour_avoiding) || way_point
      end

      def drop_reached_way_points
        @way_points.shift while @way_points.length > 1 && (@sight.walked?(@way_points.first) || key_held?(@way_points.first))
      end

      def way_point
        goal = @way_points.first
        return :lever if goal == @route.cells.last && @route.ends_at == :lever && @sight.cell == goal
        return goal if @boss_fight.cell.nil? || @sight.holds_key?(FloorReport::BOSS_KEY)

        @boss_fight.cell
      end

      def key_held?(cell)
        key = @level.key_at(*cell)
        !key.nil? && @sight.holds_key?(key)
      end

      def pull_lever
        lever_east = @level.wall_code(@sight.cell[0] + 1, @sight.cell[1]) == LEVER_WALL_CODE
        @walker.press_into_wall(lever_east ? 0 : Sight::VIEW_UNITS_PER_TURN / 2)
      end
    end
  end
end
