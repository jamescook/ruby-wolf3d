# frozen_string_literal: true

module Wolf3D
  # EVERY FLOOR THE CARTRIDGE HOLDS, and the one idea that makes more than one of them possible.
  #
  # THE PROBLEM. Everything this renderer reads is a table in the cartridge, built while the ROM
  # is: the map, which cells stop a foot, where each door is and what it wears, where the walls
  # that move started, where every guard stands, what is lying on the floor. All of it was built
  # for one floor and read from nought.
  #
  # THE ANSWER IS NOT SIXTY COPIES OF THE CODE. It is one copy of the code and sixty of the DATA:
  # every table holds all the floors end to end, and reading one is the same read with a number
  # added. That number is set once when a floor starts and does not change while it is played, so
  # what it costs in the walk that reads the map thousands of times a frame is a single add.
  #
  # WHERE EACH FLOOR'S SLICE BEGINS is settled here, while building. The game does not look it up:
  # starting a floor runs one arm per floor that sets the handful of numbers for it, which is a
  # great deal of code that runs a few times a game and none at all while it is being played.
  #
  # WHAT IS NOT CONCATENATED is the state a floor is played with — how far each door has swung,
  # which guards are still up, what has been taken. Those are lists in the console's memory and
  # they are sized for the WORST floor rather than for all of them added together, because only
  # one floor is ever being played. That is also why a door in the map is numbered within its own
  # floor and not across the whole cartridge.
  class Floors
    # One floor, and everything read off it while building.
    Floor = Data.define(:index, :level, :doors, :pushwalls, :lifts, :guards, :scenery)

    include Enumerable

    attr_reader :floors

    # +maps+ is the whole GAMEMAPS; +which+ the floor numbers to ship, in the order the game
    # plays them. +vswap+ is wanted only because a door's picture comes out of it.
    # +holding+ says whether the lists played with are sized for these floors or for any floor of
    # the original (Holding).
    # +start_moved+ says the first floor's start was moved by the start setting, so the build knows
    # where play starts even where it reads the floors themselves from a pack (FloorTables).
    def self.from(maps, vswap, which, holding: Holding.trimmed, start_moved: false)
      new(which.map do |index|
        level = maps[index]
        Floor.new(index: index, level: level,
                  doors: Doors.new(level, vswap),
                  pushwalls: Pushwalls.new(level),
                  lifts: Elevator.new(level),
                  guards: Guards.new(level),
                  scenery: Scenery.new(level))
      end, episodes_of_ten: maps.episodes_of_ten?, holding: holding, start_moved: start_moved)
    end

    # FLOORS NOT READ, by number alone: what a whole build holds, whose floors are read from its
    # data pack after it is built (FloorUnpacking, FloorTables), so nothing while building may ask a
    # map about one. +which+ are the floor numbers, sixty for the whole game. +start+ is the first
    # floor's own Level where the start setting moved where play starts, which the build then knows
    # itself; every other floor has no Level and no readers.
    def self.unread(which, holding:, start: nil)
      raise ArgumentError, "floors not read are for a whole build, which keeps room for anything (Holding)" unless holding.whole?

      floors = which.each_with_index.map do |index, n|
        Floor.new(index: index, level: (start if n.zero?), doors: nil, pushwalls: nil, lifts: nil, guards: nil,
                  scenery: nil)
      end
      new(floors, holding: holding, start_moved: !start.nil?, unread: true)
    end

    # Every release's maps are 64 by 64 (MAPHEAD and GAMEMAPS), which is what floors not read are.
    UNREAD_SIDE = 64

    # ...and the one-floor case, given the pieces already made rather than making them again.
    #
    # NOTHING IS MADE UP HERE. A piece left out was left out on purpose — a floor built with no
    # scenery is a game that draws nothing standing in the rooms, which is what the tests of the
    # doors and their keys are — so a nil stays a nil rather than becoming an empty one.
    def self.of(level:, doors:, pushwalls:, lifts: nil, guards: nil, scenery: nil)
      new([Floor.new(index: 0, level: level, doors: doors, pushwalls: pushwalls,
                     lifts: lifts, guards: guards, scenery: scenery)])
    end

    # +episodes_of_ten+ says the release these floors come from is Wolfenstein's own layout — see
    # #episodes_of_ten?.
    # +unread+ says the floors are numbers alone (Floors.unread).
    def initialize(floors, episodes_of_ten: true, holding: Holding.trimmed, start_moved: false, unread: false)
      raise ArgumentError, "a game needs at least one floor" if floors.empty?

      @floors = floors
      @episodes_of_ten = episodes_of_ten
      @holding = holding
      @start_moved = start_moved
      @unread = unread
      # Read once while building: which kinds of enemy a floor holds is asked as the game plays too.
      @kinds = holding.whole? ? Enemy::ALL.map(&:name) : floors.flat_map { |floor| floor.guards&.kinds || [] }.uniq
      return if unread

      refuse_mixed_sizes!
      refuse_overfull_floors!
    end

    # Are these floors numbers alone, read from a pack after the build (Floors.unread)?
    def unread? = @unread

    attr_reader :holding

    # Was the first floor's start moved by the start setting?
    def start_moved? = @start_moved

    # IS THE RELEASE EPISODES OF TEN, the last of each its secret floor? Wolfenstein's are, the
    # shareware's one episode as much as the registered six. Spear of Destiny is not — see
    # Maps#episodes_of_ten? — so a floor's place in it says nothing about episodes or secret
    # floors.
    def episodes_of_ten? = @episodes_of_ten

    # How many floors an episode is. It is a fact about the map set rather than about this
    # cartridge's slice of it, so it is kept where the maps are read.
    PER_EPISODE = Maps::PER_EPISODE

    # How many episodes the floors of a cartridge reach into, counting from the first.
    def self.episodes_in(floors) = (floors.map(&:index).max / PER_EPISODE) + 1

    def count = @floors.length
    def each(&) = @floors.each(&)
    def [](index) = @floors[index]
    def first_floor = @floors.first

    # WHICH EPISODES THIS CARTRIDGE CAN OFFER, and which of its own floors each one starts at.
    # Counted from 1, the way the game numbers them.
    #
    # An episode is only offered when its FIRST floor is here. A cartridge built from the
    # middle of one — which is what the dial for measuring a later floor's cost makes — holds
    # floors that no menu can start you on, and saying so is better than offering an episode
    # that begins in the wrong place.
    def episodes
      @floors.each_with_index.filter_map do |floor, slot|
        [(floor.index / PER_EPISODE) + 1, slot] if (floor.index % PER_EPISODE).zero?
      end.to_h
    end

    # Every floor is the same shape, which is what lets one number reach into the map table: the
    # slice of floor N starts at N times the cells in one. Wolfenstein's own levels are all 64 by
    # 64 and the reader would have to change for anything else, so this is checked rather than
    # assumed — a mixed set would read every map after the first from the wrong place.
    def width = @unread ? UNREAD_SIDE : first_floor.level.width
    def height = @unread ? UNREAD_SIDE : first_floor.level.height
    def cells = width * height

    # Where floor N's own cells begin in the map table.
    def map_base(n) = n * cells

    # WHERE EACH FLOOR'S SLICE OF A LIST BEGINS, by name. A floor's doors sit after every door of
    # every floor before it, and so on for each kind of thing a floor holds a list of.
    def first_of(kind, n) = @floors.take(n).sum { |floor| how_many(kind, floor) }
    def count_of(kind, n) = how_many(kind, @floors[n])

    # How many of a thing each floor holds, in order.
    def counts_of(kind) = @floors.map { |floor| how_many(kind, floor) }

    # ...and the most any one floor holds, which is what the lists played with are sized for.
    def most(kind) = counts_of(kind).max

    # ...which is at least one, because a list must have room for something. A whole build keeps
    # the room any floor of the original may need (Holding::ROOM).
    def room_for(kind) = @holding.room_for(kind) || [most(kind), 1].max

    # Does no floor in the cartridge hold any of this at all? Then none of the code for it is
    # emitted — a game with no doors anywhere pays nothing for doors. A whole build holds the code
    # for everything, since the release loaded into it later may have any of it.
    def no_floor_has?(kind) = !@holding.whole? && most(kind).zero?

    # A table must hold something, and a floor need hold none of a kind of thing — there are
    # levels with no doors and plenty with nothing secret in them. One unused entry keeps the
    # table legal, and nothing ever reads it because nothing ever meets one of these.
    def self.at_least_one(values) = values.empty? ? [0] : values

    KINDS = %i[doors pushwalls lifts guards pieces].freeze

    # THE KINDS OF ENEMY THESE FLOORS CAN MEET, by name: those standing on any of them, or every kind
    # the game knows in a whole build.
    attr_reader :kinds

    private

    def how_many(kind, floor)
      case kind
      when :doors     then floor.doors.count
      when :pushwalls then floor.pushwalls.count
      when :lifts     then floor.lifts&.count || 0
      when :guards    then floor.guards&.count || 0
      when :pieces    then floor.scenery&.count || 0
      when :exits     then floor.level.exits.length
      when :secret_cars then floor.lifts&.secret_cars&.length || 0
      # Rooms beyond the first: a floor of one room has nothing a door can shut off.
      when :rooms_beyond_one then [Rooms.rooms_in(floor.level).length - 1, 0].max
      else raise ArgumentError, "no such thing on a floor: #{kind}"
      end
    end

    # A floor with more than a whole build keeps room for would overrun its lists while it plays.
    def refuse_overfull_floors!
      return unless @holding.whole?

      KINDS.each do |kind|
        floor = @floors.max_by { |one| how_many(kind, one) }
        next if how_many(kind, floor) <= room_for(kind)

        raise ArgumentError, "Floor #{floor.index + 1} holds #{how_many(kind, floor)} #{kind}. A whole build has room " \
                             "for #{room_for(kind)} on one floor. Build this copy trimmed: set hold=trimmed."
      end
    end

    def refuse_mixed_sizes!
      odd = @floors.find { |floor| floor.level.width != width || floor.level.height != height }
      return unless odd

      raise ArgumentError,
            "floor #{odd.index} is #{odd.level.width}x#{odd.level.height} and floor " \
            "#{first_floor.index} is #{width}x#{height}. Every floor in one cartridge must be " \
            "the same size, because the map table holds them end to end."
    end
  end
end
