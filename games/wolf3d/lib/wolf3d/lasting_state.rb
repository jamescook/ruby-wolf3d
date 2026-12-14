# frozen_string_literal: true

module Wolf3D
  # WHAT A SAVED GAME HOLDS: everything about a game in progress that lasts from one pass to the
  # next and is not worked out again from the rest. Where the player stands, what they carry, how
  # far open each door is, where every guard is and what he is doing.
  #
  # KEEPING A THING IS SAID WHERE IT IS DECLARED. A part gives its variable its first number and
  # hands it over on the next line (`@left = START`, `@lasting.keep @left`), and declares a
  # list or a pool through here (`@lasting.list :doors, ...`), beside the comment that says what the
  # thing is. So there is no second list of what a save holds to fall out of step with the first.
  #
  # A NUMBER IS KEPT BY A `keep` CALL ON THE LIST, WRITTEN OUT WHERE THE NUMBER IS. Setup runs as
  # plain Ruby, so `keep` is handed the number Ruby holds, and the compiler reads the line that
# called it to find which place the number lives in. What `new` hands back IS a framework
# `save_list`, so `@lasting.keep @left` is the list's own `keep` and that line is the one read. A
# method of ours that passed the number on would show the compiler only its own line.
  #
  # WHAT IS NOT IN IT is a part's `game_variables ..., saved: false`, or working room that only a
  # pass writes before it reads. Working room, which nothing reads from one pass to the next. Or a
  # thing worked out from the rest, such as where the floor being played has its slice of each
  # table: a load puts the floor back, and Playthrough's :resume works the slices out again from
  # it. The few things that last and are still not saved are in LEFT_OUT, each with its reason.
  #
  # THE FRAMEWORK HOLDS THE GAME TO THIS while the cartridge is built: a game that says
  # `saves_keep_everything except: LastingState::LEFT_OUT.keys` will not build while any variable,
  # list or pool that is not working room is neither kept nor left out on purpose.
  module LastingState
    # WHAT A SAVED GAME LEAVES OUT ON PURPOSE, though it lasts, and why. Each is the original's own
    # choice: SaveTheGame (wl_main.cpp) writes the game's state and the floor's, and none of these.
    # The names are what the framework's `saves_keep_everything` is told to leave out.
    LEFT_OUT = Ractor.make_shareable({
      random_numbers: "The original never writes rndindex, so a loaded game rolls on from " \
                      "wherever the numbers have got to, and the guard who was going to miss " \
                      "may hit."
    })

    # The framework's save list for one cartridge, with `list` and `pool` added to it. It is not
    # a class of our own because the list's `keep` has to be the one the game calls: a method of
    # ours in between would hide the line the compiler reads.
    def self.new(build:)
      list = build.save_list
      names = []
      # A thing declared as +name+ by +declaring+ and kept. The checks come before it is
      # declared, so a refused name never reaches the cartridge.
      declare = lambda do |name, &declaring|
        check_name!(name, names)
        names << name
        thing = declaring.call
        list.keep thing
        thing
      end
      # A list, declared and kept: every item, and how many there are.
      list.define_singleton_method(:list) { |name, **options| declare.call(name) { build.list(name, **options) } }
      # A pool, declared and kept WHOLE: every field of every slot, and which slots are live. The
      # framework puts the pool back slot for slot, so the next one spawned lands where it would
      # have.
      list.define_singleton_method(:pool) { |name, **options| declare.call(name) { build.pool(name, **options) } }
      list
    end

    # Handing everything over to a save record (the framework's `save_data`) is the list's own
    # `keep_in`: what has been kept so far, and everything kept after. A cartridge that keeps
    # anything and never calls it does not build, since nothing kept would be saved.

    def self.check_name!(name, names)
      if name.start_with?("_")
        raise ArgumentError, "A saved game cannot keep :#{name}. A name that starts with an " \
                             "underscore is working room, and a save never holds it. To fix " \
                             "this, declare :#{name} with the builder, or name it without the " \
                             "underscore."
      end
      return unless names.include?(name)

      raise ArgumentError, "The game declares :#{name} twice as lasting state. To fix this, " \
                           "give one of the two a different name."
    end
    private_class_method :check_name!
  end
end
