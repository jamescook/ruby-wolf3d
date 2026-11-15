# frozen_string_literal: true

module Wolf3D
  class Pilot
    # WHO TO SHOOT AND HOW. Each pass it settles on the man to deal with, and it answers the buttons
    # for shooting him where it stands or from behind something.
    class Gunfight
      SIGHT_CELLS = 11.0

      # How long a person takes to react, and how near a man has to be for it to shoot sooner.
      REACTION_PASSES = 15
      POINT_BLANK_CELLS = 2.0

      # A man this near is fought even by a player running past the rest.
      CLOSE_BY_CELLS = 4.0

      # How long it can stand in one cell before whoever is near counts as in the way.
      STUCK_SHOOT_PASSES = 8

      # This much shooting that hurts nobody means a man behind something, so it ignores everybody
      # for half as long and walks on.
      FUTILE_FIGHT_PASSES = 300
      IGNORE_MEN_PASSES = 150

      # Rounds it will not spend on anybody who is not in the way.
      KEEP_ROUNDS = 15

      # With no bullets it walks at the man, once it is this nearly facing him.
      WALK_INTO_FIGHT_VIEW_UNITS = Walker::WALK_WITHIN_VIEW_UNITS / 2

      # OUT FOR THIRTY-FIVE PASSES IN EVERY FIFTY-FIVE, once it has been hurt at all, and it looks
      # this far for a corner. It never picks a cell this close to the man: a guard's shot does
      # more the nearer he stands (T_Shoot), and at a cell or so a hit took 30 to 40 of a full life on
      # the fourth floor of the hardest setting.
      PEEK_PASSES = 55
      PEEK_OUT_PASSES = 35
      PEEK_FROM_HEALTH = 90
      PEEK_STEPS = 5

      # WHAT DISTANCE IS WORTH, by the original's own dice: a guard's shot is T_Shoot (wl_act2.cpp)
      # and the player's is GunAttack (wl_agent.cpp). Distance there is in whole cells along the
      # longer axis (dist), so a diagonal is no further than straight. Per shot, on average:
      #
      #   cells | guard on player: standing  running  from behind | player on man | rounds to kill
      #         |                                                   |               | guard 25  officer 50
      #     1   |                     30        18        31        |      32       |   1.5      2
      #     3   |                     13         7        14        |      21       |   2        3
      #     4   |                      6         3         7        |      17       |   2        4
      #     6   |                      5         2         6        |      15       |   2.5      4
      #     8   |                      4         1         6        |      13       |   3        5
      #    10   |                      3         0         5        |      11       |   3.5      6
      #    16   |                      0         0         4        |       5       |   7       12
      #
      # A guard's hit falls from 0-63 inside two cells to 0-31 inside four and 0-15 beyond, and his
      # chance to hit loses 16 in 256 a cell (8 when the player cannot see him, which is the "from
      # behind" column). The player's damage only falls from 0-63 to 0-42, and beyond four cells he
      # misses more the further it is, so a kill costs more rounds there, not much more health.
      # Running (Walker#run_or_open: holding A, or a walk with a sidestep) takes 96 in 256 off every
      # guard's chance to hit. An SS shoots as if two thirds as far (dist*2/3).
      #
      # So it fights from KEEP_AWAY_CELLS or more: from four cells a kill costs about a round more
      # than at one cell, and about a quarter of the health. It never peeks out to a cell nearer the
      # man than that, and a man nearer than that while it stands and shoots is backed away from.
      KEEP_AWAY_CELLS = 4
      # AS FAR AS IT CAN, NOT FOUR OR NOTHING. Where no cell four off will do it takes three, then two,
      # never one: the steepest step in the table is between one cell and two, where his hit halves.
      # Held to four alone it often found no cell at all, and stood, or walked at him.
      KEEP_AWAY_LADDER = [KEEP_AWAY_CELLS, 3, 2].freeze

      # How far a cell is from the point (x, y), the way T_Shoot and GunAttack count it.
      def self.cells_apart((cell_x, cell_y), x, y) = [(x.floor - cell_x).abs, (y.floor - cell_y).abs].max

      # How long a man who stepped out of sight stays where it thinks he is.
      REMEMBER_PASSES = 120

      attr_reader :target

      def initialize(sight, walker)
        @sight = sight
        @walker = walker
        @sight_passes = 0
        @fight_passes = 0
        @ignore_men_passes = 0
        @men_in_sight = []
      end

      # Settle who the target is this pass, unless shooting has stopped doing any good.
      def update
        start_ignoring_men_after_futile_fight
        if @ignore_men_passes.positive?
          @ignore_men_passes -= 1
          @men_in_sight = []
          @target = nil
        else
          @men_in_sight = men_in_view
          @target = pick_target(@men_in_sight)
          @target_number = @target&.number
        end
        @sight_passes = @target ? @sight_passes + 1 : 0
        note_last_seen
      end

      # WHERE IT LAST SAW THE MAN IT WAS FIGHTING, while that is fresh and he is still standing. Out
      # of sight behind a doorway he is not forgotten: it keeps the gun on that spot and steps out
      # to it again.
      def last_seen
        return nil unless @last_seen && @passes_unseen <= REMEMBER_PASSES
        return nil unless @sight.men.any? { |man| man.number == @last_seen_number }

        @last_seen
      end

      def blocking_way?(man)
        @sight.distance_to_man(man) < POINT_BLANK_CELLS || @sight.stuck_passes > STUCK_SHOOT_PASSES
      end

      def close_by?(man) = @sight.distance_to_man(man) < CLOSE_BY_CELLS

      def reacted_to?(man)
        @sight_passes >= REACTION_PASSES || @sight.hurt? || @sight.distance_to_man(man) < POINT_BLANK_CELLS
      end

      # Stand and shoot.
      def fight(man)
        buttons = aim_and_fire(man)
        return buttons + [:up] if @sight.ammo.zero? && @sight.view_error_to(man.x, man.y).abs < WALK_INTO_FIGHT_VIEW_UNITS

        buttons + back_away_buttons(man.x, man.y)
      end

      # Turn the gun onto him and fire once it is on him, and nothing else: whoever calls it may step
      # anywhere meanwhile (FloorPlay, a clip picked up under fire).
      def aim_and_fire(man)
        @fight_passes += 1
        error = @sight.view_error_to(man.x, man.y)
        tolerance = @sight.aim_tolerance(@sight.distance_to_man(man))
        buttons = @sight.turn_buttons(error, tolerance)
        buttons << :b if error.abs <= tolerance && @sight.trigger_down?
        buttons
      end

      # HIT AND RUN. Out sideways to shoot and back in when hurt, the gun on him while it can see
      # him. With a wall between them the view stays on the spot it last saw him or was told of,
      # and never follows him through the wall. +within+ is how many steps out it goes, and
      # +avoiding+ answers yes for cells it will not step into (Standoff: where several could shoot).
      def fight_from_corner(x, y, within: PEEK_STEPS, avoiding: nil)
        @fight_passes += 1
        in_his_sight = @sight.clear_line_to?(x, y)
        hiding = @sight.health < PEEK_FROM_HEALTH && (@sight.pass % PEEK_PASSES) >= PEEK_OUT_PASSES
        return hiding ? [] : step_into_sight(x, y, within, avoiding) unless in_his_sight

        error = @sight.view_error_to(x, y)
        tolerance = @sight.aim_tolerance(@sight.distance_to(x, y))
        buttons = @sight.turn_buttons(error, tolerance)
        buttons << :b if error.abs <= tolerance && @sight.trigger_down?
        hiding ? buttons + step_into_cover(x, y) : buttons + back_away_buttons(x, y)
      end

      # A ROUND FIRED TO BE HEARD, which calls every man in a room joined to this one (wl_state.cpp,
      # SightPlayer, madenoise). With the pistol: every gun spends the same rounds, but a tap of the
      # pistol is one round where the chain gun fires again on its way back, two (Weapons). The
      # select button steps through the guns and swaps at once, so it steps to the pistol first.
      # It never spends below WAKE_KEEPS_ROUNDS, which are for the men who come.
      WAKE_KEEPS_ROUNDS = 30

      def wake_shot
        return [] unless @sight.ammo > WAKE_KEEPS_ROUNDS
        return swap_to(Weapons::PISTOL) unless @sight.weapon == Weapons::PISTOL

        @sight.trigger_down? ? [:b] : []
      end

      # Back to the best gun it has, a press at a time, for a man in sight.
      def best_gun_buttons
        return [] if @sight.ammo.zero? || @sight.weapon == @sight.best_weapon

        swap_to(@sight.best_weapon)
      end

      private

      def swap_to(gun) = @sight.weapon != gun && @sight.press_at_intervals? ? [:select] : []

      def start_ignoring_men_after_futile_fight
        total = @sight.men.sum(&:hit_points)
        @fight_passes = 0 if total != @hit_points_left
        @hit_points_left = total
        return unless @fight_passes > FUTILE_FIGHT_PASSES

        @ignore_men_passes = IGNORE_MEN_PASSES
        @fight_passes = 0
      end

      # Whoever it can see in front of it. A wound says somebody is there, so while it hurts it turns
      # to a man beside or behind it as well.
      def men_in_view
        @sight.men.select do |man|
          @sight.distance_to_man(man) < SIGHT_CELLS && (@sight.on_guard? || @sight.in_view?(man.x, man.y)) &&
            @sight.clear_line_to?(man.x, man.y)
        end
      end

      # It finishes the man it is shooting: turning to whoever is nearest this moment wastes the gun.
      def pick_target(men)
        men.find { |man| man.number == @target_number } || men.min_by { |man| @sight.distance_to_man(man) }
      end

      def note_last_seen
        if @target
          @last_seen = [@target.x, @target.y]
          @last_seen_number = @target.number
          @passes_unseen = 0
        elsif @last_seen
          @passes_unseen += 1
        end
      end

      # A MAN WHO SEES YOU TAKES A MOMENT TO SHOOT, and so does turning. So it turns behind cover, and
      # steps out sideways only once the gun is on the spot: the first pass he is in line is a shot.
      def step_into_sight(x, y, within, avoiding)
        error = @sight.view_error_to(x, y)
        tolerance = @sight.aim_tolerance(@sight.distance_to(x, y))
        return @sight.turn_buttons(error, tolerance) if error.abs > tolerance

        first_step = first_step_to_line(x, y, wants_line: true, within: within, avoiding: avoiding)
        first_step ||= @walker.set_path_to([x.floor, y.floor]) unless avoiding
        return [] unless first_step

        buttons = @walker.step_or_open_buttons(first_step)
        pull_early?(first_step, x, y) ? buttons + [:b] : buttons
      end

      # A GUN FIRES A STAGE AFTER ITS TRIGGER (Weapons::STAGE_PASSES), so the trigger goes down
      # behind cover when the very next step is into his line: the round leaves as it arrives,
      # not a stage later while he has it in his sights.
      def pull_early?(step, x, y)
        @sight.ammo.positive? && @sight.trigger_down? && @sight.clear_line?(step[0] + 0.5, step[1] + 0.5, x, y)
      end

      # A step further from a man at (x, y) nearer than KEEP_AWAY_CELLS, the gun still on him, into a cell no
      # more men can see than here (Standoff.exposure). None when no step is further, or every one
      # is more exposed, or it has no rounds and has to walk at him.
      def back_away_buttons(x, y)
        here = Gunfight.cells_apart(@sight.cell, x, y)
        return [] if here >= KEEP_AWAY_CELLS || @sight.ammo.zero?

        exposed = Standoff.exposure(@sight.cell, @sight)
        away = @walker.neighbours(@sight.cell).reject { |cell| @sight.door?(cell) }
                      .select { |cell| Gunfight.cells_apart(cell, x, y) > here && Standoff.exposure(cell, @sight) <= exposed }
                      .max_by { |cell| Gunfight.cells_apart(cell, x, y) }
        away ? @walker.step_or_open_buttons(away) : []
      end

      def step_into_cover(x, y)
        first_step = first_step_to_line(x, y, wants_line: false) || @walker.set_path_to([x.floor, y.floor])
        first_step ? @walker.step_or_open_buttons(first_step) : []
      end

      # The first step to the nearest cell that has a line to him, or has none.
      # The first step to the nearest cell that has a line to him, or has none, at the furthest of
      # KEEP_AWAY_LADDER it can find one: no cell that far, the next nearer, never one inside the last.
      def first_step_to_line(x, y, wants_line:, within: PEEK_STEPS, avoiding: nil)
        KEEP_AWAY_LADDER.each do |cells|
          step = first_step_to_line_at(x, y, cells, wants_line: wants_line, within: within, avoiding: avoiding)
          return step if step
        end
        nil
      end

      def first_step_to_line_at(x, y, nearest_cells, wants_line:, within:, avoiding:)
        too_near = ->(cell) { Gunfight.cells_apart(cell, x, y) < nearest_cells }
        shunned = avoiding ? ->(cell) { too_near.call(cell) || avoiding.call(cell) } : too_near
        @walker.first_step_towards_nearest(within: within, avoiding: shunned) do |cell|
          @sight.clear_line?(cell[0] + 0.5, cell[1] + 0.5, x, y) == wants_line
        end
      end
    end
  end
end
