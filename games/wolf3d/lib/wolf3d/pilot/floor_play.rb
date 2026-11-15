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
        @plan = FloorPlan.for(level, @sight, @walker, @gunfight) if @strategy.stand_off?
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
      #   heal              badly hurt: to the nearest health, fighting back only
      TACTICS = %i[boss_fight kite_boss hold_door clear_way run_past hunt travel fight_in_open fight_from_cover
                   standoff plan heal].freeze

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
        @plan = nil if @plan&.over?
        if @plan
          @tactic = :plan
          return @plan.step(target)
        end
        health_cell = @supplies.nearest_of_kinds(%i[health]) if @sight.health < HEAL_BELOW && @strategy.stand_off?
        if health_cell && !@boss_fight.awake?
          @tactic_before = @tactic
          @tactic = :heal
          return heal(target, health_cell)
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

      # How far it walks for health by a way no man can see.
      HEAL_STEPS = 80

      # TO HEALTH BY A WAY NO LIVING MAN HAS A LINE TO, and with its back to nobody: it keeps the gun
      # on where it last saw a man and steps backwards or sideways (Walker#step_buttons), shooting him
      # if he shows. With no such way it stays in cover, the gun on that spot. Walking for health with
      # its back turned, through the room it was hurt in, is how the fourth floor's lives ended.
      # WAITING FOR A SAFE WAY HAS AN END: after this long a way only one man can see will do, a fight
      # it can take. With none it waits in cover, the gun on where it last saw a man. Only after this
      # long does it take any way, for a floor where nobody comes.
      HEAL_WAIT_FOR_ONE_PASSES = 300
      HEAL_WAIT_FOR_ANY_PASSES = 3000

      def heal(target, health_cell)
        @heal_waiting = 0 unless @tactic_before == :heal
        return @gunfight.fight_from_corner(target.x, target.y) if target

        @heal_waiting += 1
        most_seeing = @heal_waiting > HEAL_WAIT_FOR_ONE_PASSES ? 2 : 1
        unseen = lambda do |cell|
          next false if cell == health_cell

          # A doorway with anybody behind it is never walked through for health: it opens on them.
          @sight.door?(cell) ? Standoff.exposure(cell, @sight) >= 1 : Standoff.exposure(cell, @sight) >= most_seeing
        end
        unseen = nil if @heal_waiting > HEAL_WAIT_FOR_ANY_PASSES
        step = @walker.first_step_towards_nearest(within: HEAL_STEPS, avoiding: unseen) { |cell| cell == health_cell }
        threat = @gunfight.last_seen
        facing = threat ? @sight.turn_buttons(@sight.view_error_to(*threat), Walker::WALK_AIM_VIEW_UNITS) : []
        return facing unless step
        return @walker.face_cell_buttons(step) + @walker.step_or_open_buttons(step) unless threat

        facing + @walker.step_or_open_buttons(step)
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
        @secret_plan.goal || @supplies.choose_detour(leaving: @way_points.length == 1) || way_point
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
