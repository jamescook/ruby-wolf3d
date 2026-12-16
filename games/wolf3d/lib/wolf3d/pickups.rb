# frozen_string_literal: true

module Wolf3D
  # THINGS ON THE FLOOR YOU PICK UP BY WALKING OVER THEM: ammunition, food, first aid, treasure,
  # and the keys.
  #
  # It is the other half of the scenery. The same list that says which pieces stop you says which
  # are worth taking, and about a third of it is — so this adds nothing to the floor. What it adds
  # is what happens when you stand on one.
  #
  # WHY IT MATTERS MORE THAN IT SOUNDS. Without it the game hands you eight bullets and nothing
  # else ever, so it is a game you can run out of and never recover from. Ammunition on the floor
  # is what makes a floor playable at all — and the loop the whole game runs on is that a guard
  # you kill LEAVES a clip where he fell, so shooting one pays for shooting the next.
  #
  # A FULL PLAYER LEAVES IT WHERE IT IS, which is easy to get wrong and very noticeable: walk over
  # a first aid box at a hundred of health and it is still there when you come back needing it.
  # That is the original's behaviour and it is why every kind below has a "unless you are already
  # full" of its own rather than one shared test.
  #
  # WHAT IS STILL ON THE FLOOR LIVES HERE, not with the drawing, and that is deliberate: whether a
  # thing has been taken is a fact about the game, and the drawing asks about it (see
  # Billboards#look_at_piece) rather than owning it. A floor drawn by nobody still has things to
  # pick up, which is what the tests of the doors and their keys rely on.
  class Pickups
    # What lies under your feet (#find_piece_underfoot): the cell, the piece's number on this floor,
    # and its place in every floor's tables.
    game_variables :here, :piece, :slot, saved: false
    # What it gives (#take_piece): which kind, how much, and whether you took it.
    game_variables :kind, :amount, :took, saved: false

    # THE KINDS, as numbers a table can hold. Everything about a pickup that the game reads as it
    # runs is one of these plus an amount.
    NOTHING = 0
    AMMUNITION = 1
    HEALTH = 2
    TREASURE = 3
    KEY = 4
    SCRAPS = 5
    EXTRA_LIFE = 6
    WEAPON = 7

    KINDS = { ammunition: AMMUNITION, health: HEALTH, treasure: TREASURE,
              key: KEY, scraps: SCRAPS, extra_life: EXTRA_LIFE, weapon: WEAPON }.freeze

    # The caps, which are the original's. Ninety-nine rounds and a hundred of health.
    MOST_AMMO = 99
    FULL_HEALTH = FirstPerson::START_HEALTH

    # ...and the two odd ones. What is left of somebody heals one, and only when you are down to
    # this much — above it you cannot bring yourself to take it. The one-up heals ninety-nine,
    # which from any health a living player has is the same as filling it, gives twenty-five
    # rounds, and hands you a go (wl_agent.cpp, GetBonus, bo_fullheal).
    NEARLY_DEAD = 10
    ONE_UP_HEAL = 99
    ONE_UP_ROUNDS = 25

    # WHAT A GUARD'S BODY IS WORTH: half a clip, which is what the original places when one falls.
    # Half rather than whole is the whole economy of the game — killing pays for itself and does
    # not pay for more than itself.
    DROPPED_ROUNDS = 4

    # ...and what a gun lying on the floor comes loaded with. The original hands you the rounds
    # FIRST and the gun after, which is why a player who already has that gun still takes them.
    WEAPON_ROUNDS = 6

    # THE PICTURES A FLOOR NEEDS FOR WHAT IS PICKED UP, over and above the ones it ships itself:
    # what the enemies on it leave when they fall, which a floor may hold none of its own. A
    # floor with nobody on it needs none, and asks for none — and one with nothing but dogs needs
    # none either, since a dog carries nothing.
    def self.pictures(guards)
      return [] if guards.nil? || guards.empty?

      guards.kinds.filter_map { |name| Enemy[name].leaves }.uniq
            .map { |left| left == :machine_gun ? Scenery.machine_gun_picture : Scenery.clip_picture }
    end

    # +player+ is who a pickup changes. +lives+ is what hands out another go, or nil on a game that
    # does not count them.
    # +pool+ is the guards, which is where a dropped clip is kept — see #drop_guard_item. +scenery+
    # may be left out, and then the floor is read for itself: a game with no drawing still has
    # things lying on it.
    # +floors+ is every floor the cartridge holds; a game with one may hand over its `level:` and
    # `scenery:` loose instead, which is what the tests do. +this_floor+ says where the slice of
    # each table for the floor being played begins.
    # +weapons+ is what the two guns on the floor are handed to, or nil on a game with no
    # weapons to hold — and then they give their rounds and nothing else, which is what this
    # did before there was a gun to pick up. +lasting+ is what a saved game holds (see
    # LastingState).
    def initialize(build:, player:, level: nil, lives: nil, scenery: nil, pool: nil,
                   floors: nil, this_floor:, weapons: nil, lasting: LastingState.new(build:), flash:,
                   scoring:, sounds: nil)
      @b = build
      @sounds = sounds # what a thing sounds like as it is picked up
      @lasting = lasting
      @scoring = scoring # where the points for a treasure go
      @flash = flash # the screen going gold when something is taken
      @weapons = weapons
      @floors = floors || Floors.of(level: level, doors: Doors.new(level, nil),
                                    pushwalls: Pushwalls.new(level),
                                    scenery: scenery || Scenery.new(level))
      @player = player
      @lives = lives
      @this_floor = this_floor
      @pool = pool
      # Facts about the floors, settled while building and only read as the game plays.
      @machine_gun_dropped = @floors.kinds.any? { |name| Enemy[name].leaves == :machine_gun }
      @gold_key_dropped = @floors.kinds.any? { |name| Enemy[name].leaves == :gold_key }
      # How many pieces the busiest floor holds, which is what the list of what has been taken is
      # sized for. Read off the scenery this asked for rather than the floor's own, since a floor
      # that was handed none is read for itself.
      @most_pieces = @floors.holding.room_for(:pieces) || [@floors.map { |floor| scenery_of(floor).count }.max, 1].max
      declare
    end

    # Is this piece of the floor still lying there? What reads it is the drawing, which must stop
    # drawing a thing the moment it is picked up.
    def still_there(piece) = @taken[piece] == 0

    # HOW MANY TREASURES THIS FLOOR HOLDS, which is what a hundred per cent means at the end of
    # it. Settled while building, because it is a fact about the map.
    #
    # THE ONE-UP IS ONE OF THEM. It looks like a life rather than a treasure and the original
    # counts it as a treasure, in the same arm as the cross, the chalice, the bible and the
    # crown — so a floor holding one cannot be finished at a hundred per cent without taking it.
    COUNTS_AS_TREASURE = [TREASURE, EXTRA_LIFE].freeze

    # Per floor, because a share of a floor is what it means. The view asks for the one being
    # played; a one-floor game has one number.
    def treasure_total(floor = 0)
      scenery_of(@floors[floor])
        .pieces.count { |piece| COUNTS_AS_TREASURE.include?(kind_of(piece)) }
    end

    # ...and everything back on the floor, for a floor being started again. The clips guards
    # dropped need nothing said about them here: each is a field of the guard who left it, and
    # putting the guards back puts it back with him.
    def restore_pieces
      @b.repeat(@most_pieces) { |piece| @taken[piece] = 0 }
    end

    # ONE PASS OF THE GAME LOOP: what am I standing on, and what does it give me.
    #
    # A ROUTINE RATHER THAN CODE IN THE LOOP, and this one is not close. What it does on nearly
    # every pass is one table read and one test, but what it has to BE is an arm for every kind of
    # thing a floor can hold — and written straight into the game loop that measured as one and
    # three quarter K of the console's 32, which was enough to push the routine that draws the
    # guards out of the quick memory and make everything it does two and a half times dearer.
    def update
      @b.call :pick_things_up
    end
    # A GUARD HAS FALLEN, and a clip of ammunition is left in the cell he fell in. The original
    # does this in its killing code rather than in its map, which is why it is here and not in the
    # floor's own list of things.
    #
    # THE CLIP IS A FIELD OF THE GUARD, which is the whole trick and is worth its lines. Where it
    # lies is where he lies, because a body never moves again — so there is nothing to remember
    # but that he has one, and where he is answers where it is. That saves a row of places written
    # as the game runs, and it saves the walk over that row: everything that has to find a dropped
    # clip is already walking the guards.
    #
    # It also means starting the floor again needs nothing said about clips at all. A guard who is
    # standing up again has this field put back with the rest of him.
    # +slot+ is which guard, as the shooting knows him — a number rather than a row handle,
    # because that is what the piece that works out who was hit is holding.
    # +leaving+ is WHAT he left, as Enemy::LEAVES numbers it — half a clip from most of them, a
    # machine gun from an SS, and nothing at all from a dog, which carried none.
    def drop_guard_item(slot, leaving:)
      guard = { left: @pool.field_ref(:dropped, slot) } # a Hash, since a name holds a value
      guard[:left].store!(leaving)
      # A GUN YOU ALREADY HAVE IS A CLIP INSTEAD, which is the original's own line and the reason
      # an SS is worth killing twice: the first one arms you and every one after it feeds the gun.
      return if @weapons.nil?

      guard[:left].store!(CLIP_LEFT) if guard[:left] == MACHINE_GUN_LEFT && @weapons.already_has(Weapons::MACHINE_GUN)
    end

    # --- what the drawing asks -------------------------------------------------------

    # Is this guard still lying beside what he left? What asks is the drawing, which walks the
    # guards row by row and so hands one over rather than a number: a clip on the floor is a thing
    # to look at like any other, and the piece that knows how to draw one is Billboards.
    def still_dropped(guard) = guard.dropped > NOTHING_LEFT

    # WHAT CAN BE LEFT LYING, in the order Enemy::LEAVES numbers them, so a table indexed by what
    # a guard dropped hands back a picture. Nought is nothing and gets a picture nothing reads.
    NOTHING_LEFT = Enemy::LEAVES.fetch(nil)
    CLIP_LEFT = Enemy::LEAVES.fetch(:clip)
    MACHINE_GUN_LEFT = Enemy::LEAVES.fetch(:machine_gun)
    GOLD_KEY_LEFT = Enemy::LEAVES.fetch(:gold_key)

    # The pictures the things that can be left lying need, in that same order.
    def self.dropped_pictures
      [Scenery.clip_picture, Scenery.clip_picture, Scenery.machine_gun_picture,
       Scenery.gold_key_picture]
    end

    def dropped_pictures = self.class.dropped_pictures

    private

    # ONE TABLE READ AND ONE TEST is nearly all of it, on nearly every pass. The floor is asked
    # what lies on the cell under the player's feet rather than every thing on the floor being
    # asked where it is — a real floor holds a few hundred pieces, and walking that list every
    # frame to find the one you are standing on would be most of what the game does.
    def find_piece_underfoot
      @here = @this_floor.map_index(@player.x.to_i, @player.y.to_i)
      @piece = @lying_at[@here]
      if @piece > 0
        # Counted from one in the table so that nought can mean an empty cell.
        @piece -= 1
        take_piece if still_there(@piece)
      end
      @b.call :search_fallen if @pool
    end

    def declare
      b = @b

      # WHAT LIES ON EACH CELL, counted from one, and nought for a cell with nothing to take on
      # it. Only the pieces worth taking are named here — walk onto a lamp and this reads nought,
      # which is the same answer as bare floor and costs the same.
      #
      # EVERY FLOOR'S CELLS END TO END, like the map, and the number in a cell is the piece's own
      # number WITHIN ITS FLOOR — because what it reaches is whether that piece has been taken,
      # which is state a floor is played with and is sized for one floor.
      tables = @this_floor.tables
      @lying_at = tables.declare_lying_at { |floor| number_pickup_cells(floor) }

      # ...and what each of them gives. Every floor's pieces end to end, reached by adding where
      # this floor's begin — settled things rather than played-with ones, so they go the other
      # way from the numbers above. What a piece gives follows from which piece it is, so a whole
      # build keeps it once per kind of piece (FloorTables).
      #
      # A table must hold something and a floor need hold nothing, so an empty game gets one
      # entry that nothing ever reads — the table above names no piece for it to be reached by.
      pieces_of = ->(floor) { scenery_of(floor).pieces }
      @gives_kind = tables.declare_piece_rule(:gives_kind, pieces_of: pieces_of, width: :byte) { |p| kind_of(p) }
      @gives_amount = tables.declare_piece_rule(:gives_amount, pieces_of: pieces_of, width: :half) { |p| amount_of(p) }
      if @sounds
        @gives_sound = tables.declare_piece_rule(:gives_sound, pieces_of: pieces_of, width: :byte) do |p|
          @sounds.adlib_number(sound_of(p))
        end
      end

      # WHAT HAS BEEN TAKEN, which is the only thing about a floor's things that ever changes.
      # One floor's worth, since only one is ever being played.
      room = @most_pieces
      @taken = @lasting.list :thing_gone, capacity: room, width: :byte
      room.times { @taken << 0 }

      declare_scratch

      b.func(:pick_things_up) { find_piece_underfoot }
      declare_fallen_walk
    end

    # WHICH EFFECT A PIECE MAKES AS IT IS TAKEN (GetBonus, wl_agent.cpp). The first aid box has its own
    # and the two foods share one. A one-up says so through Lives, and scraps are a recording.
    TREASURE_SOUNDS = { 100 => :cross, 500 => :chalice, 1000 => :bible, 5000 => :crown }.freeze
    WEAPON_SOUNDS = { machine_gun: :machine_gun, chain_gun: :chain_gun }.freeze
    FIRST_AID_HEALTH_POINTS = 25

    def sound_of(piece)
      kind, amount = piece.bonus
      case kind
      when :ammunition then :ammo
      when :health then amount >= FIRST_AID_HEALTH_POINTS ? :first_aid : :food
      when :key then :key
      when :treasure then TREASURE_SOUNDS.fetch(amount)
      when :weapon then WEAPON_SOUNDS.fetch(amount)
      end
    end

    # THE WALK OVER THE GUARDS A ROUTINE OF ITS OWN, and taking what one of them left another.
    # The walk is nearly all of this file's time and little of its code, where taking the clip
    # is the other way round: it runs on the pass you step on one. Together they were too big
    # for the quick memory, so the walk ran from the cartridge with everything else.
    def declare_fallen_walk
      return unless @pool

      @pool.func(:take_guard_drop) { |guard| take_guard_drop(guard) }
      @b.func(:search_fallen) { take_guard_item }
    end

    def declare_scratch
      # +slot+ is the piece's place in the tables of every floor's pieces, which is its own number
      # plus where this floor's begin. Kept apart from +piece+, which stays this floor's own
      # number because that is what says whether it has been taken.
      @here = 0
      @piece = 0
      @slot = 0

      @kind = 0
      @amount = 0
      @took = 0
    end

    # WHAT THE PIECE UNDER YOUR FEET GIVES, one arm per kind. Each arm decides for itself whether
    # you can hold what it offers, and only an arm that gave something says so — that is what
    # leaves a first aid box on the floor of a player who does not need it yet.
    def take_piece
      @slot = @this_floor.piece(@piece)
      @kind = @gives_kind[@slot]
      @amount = @gives_amount[@slot]
      @took = 0

      give_ammunition(@amount) if @kind == AMMUNITION
      give_health(@amount) if @kind == HEALTH
      if @kind == TREASURE
        @scoring.pay(@amount)
        @player.treasures += 1
        @took = 1
      end
      # A KEY SETS ITS OWN BIT rather than being added on, which is the original's own `|=` and
      # matters the moment two of the same key can be had: a floor's key and the one a boss
      # leaves are both gold, and adding the gold bit twice would read as the silver one.
      if @kind == KEY
        @player.keys = @player.keys | @amount
        @took = 1
      end
      give_health(@amount) if @kind == SCRAPS && @player.health <= NEARLY_DEAD
      give_another_go if @kind == EXTRA_LIFE
      give_weapon if @kind == WEAPON

      if @took == 1
        @taken[@piece] = 1
        @flash.bonus
        @sounds&.play_adlib_number(@gives_sound[@slot]) if @gives_sound
        @sounds&.slurp if @kind == SCRAPS
      end
    end

    # A GUN ON THE FLOOR: six rounds and then the gun itself, in that order and always taken —
    # unlike a clip, which a player with ninety-nine rounds leaves where it is. You take the gun
    # whether or not you can carry another round for it, so the piece always goes.
    def give_weapon
      give_ammunition(WEAPON_ROUNDS)
      return if @weapons.nil?

      @weapons.give(@amount)
      @took = 1
    end

    def give_ammunition(rounds)
      if @player.ammo < MOST_AMMO
        @player.ammo += rounds
        @player.ammo = @player.ammo.clamp(0, MOST_AMMO)
        @took = 1
      end
    end

    def give_health(points)
      if @player.health < FULL_HEALTH
        @player.health += points
        @player.health = @player.health.clamp(0, FULL_HEALTH)
        @took = 1
      end
    end

    # The one-up, which is taken whatever state you are in: it fills the health of a player who
    # was already full, tops up the rounds of one who is not at the cap, and there is always room
    # for another go. It is the one thing on a floor that gives three.
    #
    # IT COUNTS AS TREASURE, which is not obvious and is the original's own accounting: the
    # one-up sits in the same arm of GetBonus as the cross, the chalice, the bible and the crown,
    # so a floor that holds one needs it taken for a hundred per cent. Miss this and a player who
    # collected everything is told they found four fifths of it.
    def give_another_go
      @player.health += ONE_UP_HEAL
      @player.health = @player.health.clamp(0, FULL_HEALTH)
      give_ammunition(ONE_UP_ROUNDS)
      @lives&.give_one
      @player.treasures += 1
      @took = 1
    end

    # THE CLIPS GUARDS LEFT, walked over rather than looked up, and this is the one that has to
    # be: the cartridge's map is built in and cannot say where something the game put down is.
    #
    # WHAT IS WALKED IS THE GUARDS, and the outer test is what nearly every one of them pays — a
    # comparison, on a walk the frame is making anyway for other reasons. Only a guard who is
    # lying beside a clip goes on to work out which cell he is in.
    def take_guard_item
      # The cell a guard fell in, counted the same way as the one under the player's feet — which
      # on a cartridge holding more than one floor means this floor's slice of the map, not the
      # first floor's. Compare them as different numbers and a clip is never found.
      @pool.each do |guard|
        @b.call :take_guard_drop if still_dropped(guard) && guard_cell(guard) == @here
      end
    end

    # HALF A CLIP, OR A MACHINE GUN AND SIX ROUNDS, and which is what he was carrying. A cartridge
    # with no SS on any floor emits only the first arm and pays nothing for the second.
    def take_guard_drop(guard)
      @took = 0
      unless (@weapons && @machine_gun_dropped) || @gold_key_dropped
        give_ammunition(DROPPED_ROUNDS)
        guard_left_nothing_now(guard)
        return
      end

      give_ammunition(DROPPED_ROUNDS) if guard.dropped == CLIP_LEFT
      if @weapons && @machine_gun_dropped && guard.dropped == MACHINE_GUN_LEFT
        # A gun off the floor is always taken, rounds or no rounds — the same rule as one the
        # level put there.
        give_ammunition(WEAPON_ROUNDS)
        @weapons.give(Weapons::MACHINE_GUN)
        @took = 1
      end
      # THE GOLD KEY OFF A BOSS, which is always taken — a key is the one thing you can never be
      # too full of, and it is the way out of the floor he was standing in.
      if @gold_key_dropped && guard.dropped == GOLD_KEY_LEFT
        @player.keys = @player.keys | FirstPerson::KEY_BITS.fetch(:gold)
        @took = 1
      end
      guard_left_nothing_now(guard)
    end

    # What he left has gone from the floor, if it was taken, and that is a pickup like any other.
    def guard_left_nothing_now(guard)
      if @took == 1
        @sounds&.play_adlib_named(:key) if @gold_key_dropped && guard.dropped == GOLD_KEY_LEFT
        @sounds&.play_adlib_named(:machine_gun) if @weapons && @machine_gun_dropped && guard.dropped == MACHINE_GUN_LEFT
        @sounds&.play_adlib_named(:ammo) if guard.dropped == CLIP_LEFT
        guard.dropped = NOTHING_LEFT
        @flash.bonus
      end
    end


    # A FLOOR WITH NO SCENERY IS READ FOR ITSELF, which is what the tests of the locked doors rely
    # on: a game that draws nothing standing in the rooms still has a key lying on the floor, or its
    # locked door could never be opened. Read the first time a baked table asks (a whole build reads
    # its floors from the pack instead, and never does).
    def scenery_of(floor) = (@scenery_of ||= {})[floor.index] ||= floor.scenery || Scenery.new(floor.level)

    def guard_cell(guard) = @this_floor.map_index(guard.x.to_i, guard.y.to_i)

    # --- the tables, worked out while the cartridge is built --------------------------

    # Each cell of +floor+ with something to take on it, as the piece's number counting from one;
    # nought everywhere else.
    def number_pickup_cells(floor)
      level = floor.level
      cells = Array.new(level.width * level.height, 0)
      scenery_of(floor).pieces.each_with_index do |piece, at|
        cells[(piece.y * level.width) + piece.x] = at + 1 if piece.bonus
      end
      cells
    end

    def kind_of(piece) = piece.bonus ? KINDS.fetch(piece.bonus.first) : NOTHING

    # How much of it, which for a key is the bit that key sets — the same one number a locked door
    # asks about, so nothing has to be converted where the two meet — and for a gun is which gun.
    def amount_of(piece)
      return 0 unless piece.bonus

      kind, amount = piece.bonus
      case kind
      when :key then FirstPerson::KEY_BITS.fetch(amount)
      when :weapon then Weapons::NUMBERS.fetch(amount)
      else amount
      end
    end
  end
end
