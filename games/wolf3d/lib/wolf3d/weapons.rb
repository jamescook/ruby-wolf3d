# frozen_string_literal: true

module Wolf3D
  # THE GUN IN YOUR HANDS: which one it is, what it does when you pull the trigger, and the
  # picture of it at the bottom of the screen.
  #
  # Wolfenstein has four and which one you are holding is most of how the game feels — the same
  # corridor is a different room with a chain gun in it. All four run the SAME four stages at
  # six units of time each: raise, fire, follow through, lower. What makes them different is one
  # thing, and it is what the third stage does:
  #
  #   knife         the second stage cuts                    no ammunition, and you must be
  #                                                          near enough to touch
  #   pistol        the second stage fires one round         and then it stops
  #   machine gun   ...and the third goes BACK to the        so it repeats while you hold the
  #                 second                                   button
  #   chain gun     ...and the third FIRES as it goes back   so it repeats twice as fast
  #
  # In the original that last line is not a second rate but a missing `break`: the chain gun's
  # arm falls through into the firing one. Two weapons out of one table entry.
  #
  # THE DAMAGE IS THE SAME WHICHEVER GUN IT IS. What a shot takes off a man is decided by how
  # far away he is and not by what fired it (see GuardMind) — so a chain gun is not a
  # harder-hitting pistol, it is more pistol shots. The knife is the one exception, and what
  # makes it different is a REACH rather than a falloff.
  #
  # TWO NUMBERS FOR ONE QUESTION, and this is the detail worth copying rather than tidying away:
  # what is IN YOUR HANDS and what you CHOSE are kept apart. Running a gun dry drops you to the
  # knife without forgetting the choice, so the moment a clip puts a round back the gun you
  # chose returns on its own and nobody ever picks their machine gun back up by hand.
  #
  # THERE IS NO KICK AND NO FISTS, which is the thing everyone half remembers. The knife IS the
  # melee, and it is weapon one. Doom has the fists.
  class Weapons
    game_variables in_hand: :weapon, chosen: :weapon_chosen, best: :weapon_best, stage: :weapon_stage,
                   wait: :weapon_wait

    # The attack under way: the stage that comes after this one, and whether the weapon acted on
    # this pass (#acted).
    game_variables :next, :acted, saved: false
    # #pick_picture and #draw_strips: the frame of the twenty, then where its columns begin
    # in the row of all of them; its first column holding anything, how many columns hold
    # anything, and the column being drawn.
    game_variables :shape, :column, :wide, :at, saved: false

    KNIFE = 0
    PISTOL = 1
    MACHINE_GUN = 2
    CHAIN_GUN = 3

    # Which number a name means, for the two that lie on the floor of a level.
    NUMBERS = WeaponAtlas::WEAPONS.each_with_index.to_h.freeze

    # What a game starts with, which is the original's: a knife you never lose and a pistol with
    # eight rounds in it.
    STARTING = PISTOL

    # THE FOUR STAGES OF AN ATTACK, and where the two interesting ones are.
    STAGES = 4
    AT_REST = -1
    FIRES = 1      # the stage the weapon does its one thing at the end of...
    REPEATS = 2    # ...and the one the two automatics go back to it from

    # HOW LONG A STAGE LASTS, in passes of the game loop. The original counts six of its own
    # seventieths of a second, and a pass of this game is worth about one of those — the same
    # finding the guards' clock is built on, taken from how far the player walks and turns in a
    # pass rather than from a frame rate. So six is six.
    #
    # WHAT IT COSTS IS THAT YOU CANNOT TAP FASTER THAN THE GUN CYCLES, which is the original's
    # behaviour and was not this game's: it used to fire on every press, so a pistol went as
    # fast as your thumb. Four stages is one round every twenty-four passes however hard you
    # press, and the way to fire faster is to find a better gun.
    STAGE_PASSES = 6

    # ...so this is how long one shot takes from the press to the trigger coming live again.
    CYCLE = STAGES * STAGE_PASSES

    # How far a knife reaches, in cells — near enough to touch. The original's own number, and
    # it is a hard edge rather than a falloff: inside it the knife does what it does, outside it
    # the swing simply misses.
    KNIFE_REACH = 1.5

    SQUARE = WeaponAtlas::SIDE

    # ### How big the gun is drawn
    #
    # It is not a matter of taste: the original scales the weapon's square to the height of the
    # view and centres it across the view (wolf4sdl: wl_draw.cpp, DrawPlayerWeapon, which calls
    # SimpleScaleShape (viewwidth/2, shapenum, viewheight+1)), so the square is as wide as the
    # view is tall and every frame lands in the same place.
    #
    # A texture column is this many pixels across, which here comes to two, and that is also the
    # width of a strip, so every column of the picture is drawn and none is skipped. The walls
    # are drawn four pixels to a strip and sample every other column, which is right for
    # something a corridor away and wrong for the one thing the player is looking straight at.
    # It costs nothing to do it properly: the pixels are the same either way, and only the
    # number of strips differs.
    #
    # ### A view whose height is not a whole number of squares
    #
    # A strip is a whole number of pixels, set when the game is built. On the original's screen
    # the view is 152 rows and the original's square 153 pixels a side, which no whole number of
    # pixels to a column makes. The gun is drawn square at the nearest smaller size, two pixels
    # to a column and two rows to a row, 128 a side, and stands on the bottom of the view as the
    # original's does, so the hands meet the bottom edge. On the Advance's screen the square fills
    # the view from top to bottom.
    def self.scale(screen) = screen.view_h / SQUARE
    def self.side(screen) = SQUARE * scale(screen)
    def self.left(screen) = screen.view_x + ((screen.view_w - side(screen)) / 2)
    def self.top(screen) = screen.view_y + screen.view_h - side(screen)

    # ...and on the Advance's screen, which its tests read.
    SCALE = scale(ScreenLayout::ADVANCE)
    LEFT = left(ScreenLayout::ADVANCE)

    # +atlas+ is the pictures, or nil on a build with no copy of the game to read them from —
    # and then everything below still works and simply draws nothing. +sounds+ is the recorded
    # sounds, or nil where there are none. +player+ holds the rounds the guns spend and the noise
    # a guard listens for.
    # +starting+ is what a new game puts in your hands, which is the pistol unless a cartridge
    # was built to hand you something else — a measuring and demoing dial, not a way to play.
    # See Wolf3D.armed_with. +lasting+ is what a saved game holds (see LastingState). +pictures+
    # says where the gun's pictures come from (ViewPictures).
    def initialize(build:, player:, atlas: nil, sounds: nil, starting: STARTING,
                   lasting: LastingState.new(build:), pictures: ViewPictures::Baked.new(build))
      @b = build
      @screen = ScreenLayout.of(build)
      @gun_scale = self.class.scale(@screen)
      @gun_left = self.class.left(@screen)
      @gun_top = self.class.top(@screen)
      @gun_side = self.class.side(@screen)
      @player = player
      @atlas = atlas
      @pictures = pictures
      @sounds = sounds
      @starting = starting
      @lasting = lasting
      declare
    end

    # WHICH WEAPON IS IN YOUR HANDS, which the shot reads to know whether it is a knife.
    attr_reader :in_hand

    # DID THE WEAPON ACT ON THIS PASS? True on the one pass a round leaves the barrel or the
    # knife goes in, which is what the view hangs the shot itself off — so what a weapon does to
    # a MAN stays with the men, and what it does to the player's hands stays here.
    def acted = @acted == 1

    # ONE PASS OF THE GAME LOOP: change weapon or start an attack, or carry on the one that is
    # already running.
    #
    # IT IS HERE RATHER THAN ON THE CLOCK because every button it reads is read on its EDGE —
    # the trigger and the two that change weapon alike. A routine run again for each frame that
    # a late pass answered for would fire a bullet for every one of them, and would walk two
    # weapons along on one press. See FirstPerson::PACING.
    def update
      @acted = 0
      if @stage < 0
        standing_ready
      else
        continue_attack
      end
    end

    # THE PICTURE, over the view, once the room behind it has been drawn.
    def draw
      return if @atlas.nil?

      @b.call :draw_gun
    end

    # A WEAPON OFF THE FLOOR. The original hands you six rounds and then the gun, and only
    # switches you to it when it beats what you were already carrying — so walking back over a
    # machine gun while holding a chain gun does not put you a step backwards.
    def give(which)
      if @best < which
        @best = which
        @chosen = which
        @in_hand = which
      end
    end

    # Are you already carrying this gun or a better one? What asks is a falling SS, who leaves
    # the machine gun he was carrying only if you have not got one — and half a clip if you have.
    def already_has(which) = @best >= which

    # ...and a fresh player has only the pistol, which is what dying leaves you with in the
    # original (wl_game.cpp, Died) and what a new game starts you with. A lift does not: the
    # guns you found go down it with you.
    def start_again
      @in_hand = @starting
      @chosen = @starting
      @best = @starting
      @stage = AT_REST
      @wait = 0
    end

    private

    FP = FirstPerson

    def declare
      b = @b
      # WHAT IS IN YOUR HANDS, WHAT YOU CHOSE, AND THE BEST YOU HAVE FOUND. Three numbers where
      # one looks like enough — see the note at the top of this file for why the middle one is
      # the one that matters.
      @in_hand = @starting
      @lasting.keep @in_hand
      @chosen = @starting
      @lasting.keep @chosen
      @best = @starting
      @lasting.keep @best

      # WHERE THE ATTACK HAS GOT TO, and how long this stage has left. At rest is a stage of
      # minus one rather than a flag of its own, so "am I attacking" is one comparison.
      @stage = AT_REST
      @lasting.keep @stage
      @wait = 0
      @lasting.keep @wait
      # ...and which stage comes next, worked out before the stage acts so that an automatic can
      # send itself back a step from inside its own arm.
      @next = 0
      @acted = 0

      declare_picture
    end

    def declare_picture
      return if @atlas.nil?

      b = @b
      # THE PICTURES, and WHICH COLUMNS OF EACH FRAME HOLD ANYTHING. A knife at rest is ten columns
      # of its sixty-four and the rest is room showing through, so walking those columns would be
      # the whole depth of the picture paid for nothing at all — the same saving the guards make.
      columns = @pictures.declare_gun(@atlas)
      @first_column = columns.first_column
      @last_column = columns.last_column

      @shape = 0
      @column = 0
      @wide = 0
      @at = 0

      # A ROUTINE, for the reason everything else that draws in this game is one: written into
      # the game loop it is another block of code competing for the console's quick memory with
      # the rays the frame really goes into.
      #
      # IT CARRIES ITS OWN EDGES, like the standing things, because a routine's body is built
      # where it is DECLARED and not where it is called — so the view's own clip cannot reach in
      # here. Nothing the gun draws can leave the view, but saying so costs nothing and the
      # alternative is a rule that only holds while nobody moves the numbers.
      b.func(:draw_gun) do
        b.inside @screen.view_x, @screen.view_y, @screen.view_w, @screen.view_h do
          pick_picture
          draw_strips
        end
      end
    end

    # WHICH OF THE TWENTY PICTURES: the weapon's own five, and then at rest or one of the four
    # it attacks with.
    def pick_picture
      @shape = @in_hand * WeaponAtlas::FRAMES
      @shape += @stage + 1 if @stage >= 0
    end

    def draw_strips
      b = @b
      @column = @first_column[@shape]
      @wide = @last_column[@shape] - @column + 1
      # ...and where this frame's columns begin in the row of all twenty.
      @shape = @shape * SQUARE

      b.repeat(@wide) do |step|
        @at = @column + step
        # The whole square, which is what the original scales a weapon to (see Weapons.side).
        # Every row of it is walked in the writing and hardly any in the running: the framework
        # ships where each column of a see-through picture holds pixels and walks those stretches
        # alone, so the empty sky above the gun costs the column that has none nothing at all. See WeaponAtlas for what happens when it cannot.
        b.draw_column_at :weapons, slice: @shape + @at, x: @gun_left + (@at * @gun_scale),
                                   top: @gun_top, height: @gun_side, width: @gun_scale
      end
    end

    # NOT ATTACKING, which is where the trigger is read and where a weapon can be changed. Both
    # are here rather than in every pass because that is where the original reads them — a
    # player in the middle of a shot is in a different state, and neither button reaches it.
    # That is why leaning on the trigger of a chain gun locks you into the chain gun.
    def standing_ready
      restore_chosen_weapon
      change_weapon
      start_attack
    end

    # A gun that ran dry put the knife in your hands and left your CHOICE alone, so the moment a
    # clip puts a round back the gun you chose comes back on its own. Asked of the knife first,
    # which is false on nearly every pass of the game — so a player holding a gun pays one
    # comparison for it.
    def restore_chosen_weapon
      @in_hand = @chosen if @in_hand == KNIFE && @chosen != KNIFE && @player.ammo > 0
    end

    # THE SHOULDER BUTTONS WALK THE LIST, which is what is left once the original's four number
    # keys have nowhere to go — it carries next and previous for a joystick, and this is that.
    # Both wrap, between the knife and the best you have found, and the half people get wrong is
    # going back off the first one: that lands on the best.
    #
    # WITH NOTHING TO FIRE YOU CANNOT CHANGE, which is the original's own first line: an empty
    # player is stuck holding the knife until they find a clip.
    #
    # IT STEPS FROM WHAT IS IN YOUR HANDS rather than from what you chose, which are the same
    # number whenever this can be reached at all — the one thing that parts them is running out,
    # and running out is what the line above turns away.
    # SELECT CYCLES THE WEAPONS, one button rather than two, because the shoulder buttons are
    # what a pad wants for stepping sideways — see FirstPerson#step_sideways for why a boss
    # fight needs those more than it needs a shortcut backwards through four weapons.
    #
    # It wraps at the end, so a cycle reaches everything you are carrying; there are four of
    # them at most, and the knife is one, so nothing is ever more than three presses away.
    def change_weapon
      take_next_weapon if @player.ammo > 0 && @b.pressed(:select)
    end

    def take_next_weapon
      @chosen = @in_hand + 1
      @chosen = KNIFE if @chosen > @best
      @in_hand = @chosen
    end

    # THE TRIGGER, read on its edge, so holding it down does not start a second attack — the two
    # automatics repeat from inside the attack itself rather than from another press.
    def start_attack
      if @b.pressed(:b)
        @stage = 0
        @wait = STAGE_PASSES
      end
    end

    # ...and once one has started it runs itself. A stage acts as it ENDS, which is the
    # original's own arrangement and is what lets a stage send the attack backwards: the arm
    # that acts is also the arm that says where to go next.
    def continue_attack
      @wait -= 1
      if @wait <= 0
        @wait = STAGE_PASSES
        @next = @stage + 1
        use_weapon if @stage == FIRES
        repeat_automatic_fire if @stage == REPEATS
        @stage = @next
        finish_attack if @stage >= STAGES
      end
    end

    # The weapon does its one thing: the knife goes in, and everything else fires a round.
    def use_weapon
      if @in_hand == KNIFE
        @acted = 1
        @sounds&.play_adlib_named(:knife)
      else
        fire_round
      end
    end

    # A ROUND LEAVES THE BARREL, and the gun goes quiet if that was the last one — a player with
    # nothing left is holding the knife, and the choice they made is remembered for the clip
    # they are about to go looking for.
    #
    # A GUN IS HEARD WHETHER OR NOT IT HITS ANYTHING, which is where the original puts it too:
    # GunAttack says so before it has even looked for a target. That is a noise a guard hears. The
    # knife's swing is a sound too, but one that meets nothing is no noise to a guard, and one that
    # lands makes its noise where the man cries out (GuardMind#wound_guard).
    def fire_round
      if @player.ammo > 0
        @player.ammo -= 1
        @acted = 1
        @player.noise = FP::HEARD_FOR
        play_gun_sound
        @in_hand = KNIFE if @player.ammo == 0
      end
    end

    # THE ONE LINE THAT SEPARATES THE TWO AUTOMATICS. Both go back to the firing stage while the
    # button is held; the chain gun fires on the way past as well, so it puts out two rounds in
    # the time the machine gun puts out one.
    def repeat_automatic_fire
      fire_round if @in_hand == CHAIN_GUN
      @next = FIRES if @in_hand >= MACHINE_GUN && @player.ammo > 0 && @b.held(:b)
    end

    def finish_attack
      @stage = AT_REST
      @in_hand = @chosen if @player.ammo > 0
    end

    # Each gun has its own recording, which is the one place a machine gun and a chain gun
    # differ to the ear.
    def play_gun_sound
      @sounds&.gun(@in_hand - PISTOL)
    end
  end
end
