# frozen_string_literal: true

module Wolf3D
  # The view down the corridor.
  #
  # For each strip across the screen a ray goes out from the player until it meets a wall. How
  # far it got becomes a height — near walls tall, far walls short — and a column of that wall's
  # picture is stretched to it. Do that across the screen and a flat grid of cells looks like
  # rooms you can walk through.
  class FirstPerson
    # The lift: the lever cell pulled, whether it was the secret lift, the frames until the floor
    # ends (#declare, #pull_lever).
    game_variables pulled: :lift_pulled, lift_secret: :lift_secret, lift_wait: :lift_wait
    # How tough the player chose to be, which the guards and the shots read (#declare).
    game_variables difficulty: :difficulty

    # WORKING ROOM, every name below: set, read and finished with inside one step of one frame. Each
    # line is one job's; #declare_scratch gives each its first number, in the same groups.
    #
    # Where the eye stands, the same for every ray of a view (#place_eye): its cell, and
    # how far through that cell it is and how far is left. wolf4sdl: wl_draw.cpp, CalcViewVariables'
    # focaltx/focalty and WallRefresh's xpartialdown/xpartialup and ypartialdown/ypartialup.
    game_variables :eye_cell, :eyex, :eyey, :fracx, :fracy, :backx, :backy, saved: false
    # One ray's walk from grid line to grid line (#cast): its angle and direction, the distance
    # between crossings and to the next one of each kind, the cell it has reached, which way it
    # crossed, whether it met something, and how far away that was, straight and corrected.
    game_variables :ang, :dx, :dy, :deltax, :deltay, :sidex, :sidey, :stepmx, :stepmy, :walked, :cell,
                   :side, :hit, :dist, :depth, saved: false
    # The strip the ray draws (#draw_strip, #strip): which picture, whether it is a door's, where
    # along the face the ray landed, and the column's height and top row.
    game_variables :wall, :isdoor, :wallx, :colh, :top, saved: false
    # A doorway along the ray (#meet_door): which door, the distance to its panel, whether the
    # ray reached the panel inside the doorway, and how far the panel has slid.
    game_variables :door, :mid, :edge, :slid, saved: false
    # A push wall along the ray or under a foot (#meet_pushwall, #mark_foot_walkable): which one,
    # and the cell it stands in now.
    game_variables :push, :pcell, saved: false
    # The player's move (#walk, #take_step, #free?): the step, where it would land, the cell
    # there and what the map holds in it, whether it can be stood on, and the cell the player is in.
    game_variables :stepx, :stepy, :nx, :ny, :spot, :foot, :can, :here, saved: false
    # The use button (#open_door, #use_door_or_pushwall, #pull_lever, #shove_wall): the cell in
    # front, the key a door wants, how much of the facing is east-west against north-south, and
    # the door or push wall in hand. +slot+ also serves #mark_foot_walkable.
    game_variables :ahead, :want, :across, :along, :slot, saved: false
    # Each frame's moving walls and doors (#move_walls, #declare_door_movement): the count one
    # is on, the cells a push wall has gone, and how far open a door is.
    game_variables :wait, :gone, :swing, saved: false

    # These are the view the game should have, not the view that happens to fit a frame.
    # HOW THE SCREEN IS DIVIDED ACROSS, and the width is not a free choice — it is what the
    # screen's memory wants, and picking it right makes the strips cheaper than picking it
    # small does.
    #
    # This screen keeps a colour NUMBER per pixel, one byte each, and its memory cannot take
    # a single byte — the smallest thing that can be written is a PAIR of them. So a strip
    # that starts on an even pixel and is an even number wide writes whole pairs and nothing
    # else; one that does not has to read the pair the odd end lands in, change one half of
    # it, and put both back, at every row of every strip.
    #
    # Four is the width where that goes away. A strip starts at `col * COLUMN_W`, and four
    # times anything is even, which is something the BUILD can prove rather than the game
    # having to test it — so the walk down the strip is emitted once instead of once for each
    # answer, and every row is two clean writes. Three could never be even, so it cost a
    # read-and-patch at one end of every row and both copies of the walk in the bargain.
    #
    # And a wider strip means FEWER of them: sixty rays where there were eighty, for the same
    # 240 pixels. A ray is the expensive half of this renderer, so that is a quarter of the
    # expensive half gone for nothing given up — the picture is the same number of pixels
    # either way, drawn in wider pieces.
    COLUMNS = 60
    COLUMN_W = 4

    # HOW FINELY AN ANGLE IS COUNTED, and it went up when the strips got wider so that the
    # view did not get narrower with them.
    #
    # How wide the view is comes out as COLUMNS * SPREAD, and SPREAD has to be a whole number
    # because it is what an angle steps by to reach the next strip, and an angle is a place in
    # a table. With 512 units in a turn, sixty strips one unit apart would have been a 42
    # degree view — a keyhole. Counting a turn in 1024 units instead makes each unit half as
    # much, so three of them is about what one of the old ones was, and sixty strips three
    # apart is a 62 degree view, against the original's of about 72 (the tangent of its
    # half-width is 0x8000 / (FOCALLENGTH + MINDIST); wl_main.cpp, CalcProjection).
    #
    # The tables that hold a sine and a distance for every angle double in length. They live
    # in the cartridge and are read, never written, so that costs nothing but room — and 1024
    # is still a power of two, which is what keeps an angle that walked off either end cheap
    # to bring back round (see the note on `table` about wrapping against clamping).
    TURN = 1024
    QUARTER = TURN / 4
    CROSSINGS = 48        # grid lines a ray may cross before it gives up — about 24 cells

    # HOW WIDE THE VIEW IS: three angle units per strip, which over sixty strips is about 62
    # degrees across, ten narrower than the original's. What a shot can reach does not follow
    # it: that is the original's angle (GuardMind::AIM).
    #
    # A wide view is not a neutral choice. Perspective genuinely stretches whatever sits at
    # the edge of it, and that stretch is what reads as a bend when you look ALONG a wall
    # rather than at it. This was once two units of a 512-unit turn, which made a view of 111
    # degrees, and at 111 the strip at the edge covers three times the world the strip in the
    # middle does; at 60 it covers one and a third.
    SPREAD = 3

    # The furthest one crossing can be worth. A ray running almost along an axis meets that
    # axis's lines almost never, and one over almost-nothing is too big to hold — so it is
    # held here, at a distance longer than any crossing on a map this size.
    FAR = 128.0

    # ...AND THE NEAREST A WALL CAN BE SEEN AT, which is a limit of the NUMBER rather than a
    # claim about perspective, and the two are worth keeping apart.
    #
    # The height of a column is one number divided by the distance, and a number here holds
    # about 32768 before it runs out. Nearer than about a fiftieth of a cell that division has
    # nothing left to give: it stops at 32768, and then rounding the answer to the nearest whole
    # pixel adds a half to a number with no room for one, which turns it NEGATIVE. A negative
    # height draws nothing, and it is written into what the room's standing things read to know
    # what is in front of them — so a strip too close showed no wall AND let every guard in the
    # level show through it. Walk one step too near a corner and you can see through the world.
    #
    # A fiftieth of a cell is nearer than a player can be pushed by anything but this, and at
    # that distance the wall fills the screen several times over either way — what the cap
    # changes is which two texels of the brick are stretched across it, which is nothing anyone
    # can see. It is not the height cap this renderer used to have and does not want back: that
    # one held a wall short across the whole last half-cell, where a player can see it plainly.
    NEAREST = 0.02

    # HOW FAR OPEN A DOOR IS: 0 is shut and 1 is out of the way, which is the same thing the
    # ray asks about, so nothing has to be converted where the two meet.
    DOOR_WIDE = 1.0
    DOOR_STEP = 0.05         # a frame, so about half a second to swing
    DOOR_LINGER = 180        # and three seconds standing open before it shuts again

    # How long the lever stands pulled before the floor ends, WHEN THE COPY OF THE GAME BEING
    # BUILT FROM DOES NOT HOLD THE LIFT'S RECORDING — the shareware release does not. Otherwise
    # the recording decides it: see lift_wait_frames.
    #
    # Forty is what the registered copy's own sound comes to, so the two agree and a shareware
    # build feels the same as a registered one.
    LIFT_WAIT = 40
    DOOR_WALKABLE = 0.75     # open this far and you fit through
    DOOR_REACH = 0.75        # how far in front of you a door is close enough to open

    # Which bit of what the player carries each key is.
    KEY_BITS = { gold: 1, silver: 2 }.freeze

    TEX = WallAtlas::SIDE # a wall picture is this many columns across...
    PAIR = TEX * 2        # ...and each wall keeps two of them, lit then dark

    # ### The Advance's screen
    #
    # The view is laid out for the screen the build is for (ScreenLayout, read through #layout).
    # These are the Advance's, which the parts of the game laid out for that screen alone still
    # read, and which its tests read.
    ACROSS = ScreenLayout::ADVANCE.screen_w   # Pixels across the screen
    DOWN = ScreenLayout::ADVANCE.screen_h     # ...and down it

    # HOW MUCH OF THE SCREEN THE VIEW GETS. The status bar takes the rest, along the bottom, the
    # way the original arranges it — and the eye line sits in the middle of what is left, because
    # the middle of the VIEW is what a horizon is, not the middle of the screen.
    VIEW_H = ScreenLayout::ADVANCE.view_h
    HORIZON = ScreenLayout::ADVANCE.horizon

    # HOW TALL A WALL ONE CELL AWAY STANDS, and it is not a free choice. It is the distance
    # from the eye to the screen measured in pixels, and that follows from how wide the view
    # is: a narrower view is a longer lens, and a longer lens makes everything bigger. Pick it
    # independently of SPREAD and the picture is stretched one way or the other — walls too
    # squat for the width of the view, or too tall for it.
    #
    # ### Two projections
    #
    # On the Advance's screen each strip's ray is SPREAD past the one before, so the view is as wide
    # as its strips make it: about 62 degrees over sixty.
    #
    # On the original's screen, the view is the original's own. CalcProjection gives
    # the ray through each pixel the angle whose tangent is its distance from the middle over the
    # focal length (wolf4sdl: wl_main.cpp), so the screen is a flat window and the view is about 72
    # degrees however wide it is: the edge's tangent is VIEWGLOBAL / 2 over FOCALLENGTH + MINDIST.
    # A table holds the angle of each strip's middle (#strip_turns), rounded to a unit of TURN.
    def self.half_view(layout) = (layout.strips - 1) * SPREAD / 2.0 # Angle units from the middle to the edge

    # The tangent of the angle from the middle of the view to its edge.
    def self.edge_tangent(layout)
      return ORIGINAL_EDGE_TANGENT if layout.original_screen?

      Math.tan(half_view(layout) * 2 * Math::PI / TURN)
    end

    def self.wall_scale(layout) = (layout.view_w / 2) / edge_tangent(layout).to_f

    # Each strip's angle from the middle of the view, in units of TURN, where the original's
    # projection is used; nil where the strips are SPREAD apart.
    def self.strip_turns(layout)
      return nil unless layout.original_screen?

      half = layout.view_w / 2.0
      focal = wall_scale(layout)
      Array.new(layout.strips) do |col|
        middle = (col * COLUMN_W) + (COLUMN_W / 2.0) - half
        (Math.atan(middle / focal) * TURN / (2 * Math::PI)).round
      end
    end

    # The original's projection (wolf4sdl: wl_main.cpp, FOCALLENGTH and VIEWGLOBAL; wl_def.h, MINDIST),
    # in its global units, where a cell is 0x10000.
    FOCAL_LENGTH = 0x5700
    MIN_DIST = 0x5800
    VIEW_GLOBAL = 0x10000
    # ...and the tangent of the angle from the middle of its view to the edge, VIEWGLOBAL / 2 over
    # FOCALLENGTH + MINDIST, the same however wide the view is (CalcProjection). GuardMind::AIM is
    # read from it too.
    ORIGINAL_EDGE_TANGENT = Rational(VIEW_GLOBAL / 2, FOCAL_LENGTH + MIN_DIST)

    HALF_VIEW = half_view(ScreenLayout::ADVANCE)
    WALL_SCALE = wall_scale(ScreenLayout::ADVANCE)

    # How far a step goes in one pass, which is the original's BASEMOVE * MOVESCALE in one of its units.
    WALK = 0.0801

    # HOW FAR LEFT OR RIGHT TURNS YOU IN ONE PASS, in units of TURN, walking and with A held. The
    # original adds BASEMOVE 35 a tic to its turn walking and RUNMOVE 70 running (wl_play.cpp,
    # PollKeyboardMove), and the angle moves that many twentieths of a degree (ANGLESCALE, in
    # wl_agent.cpp ControlMovement): 1.75 degrees and 3.5. Of a 1024-unit turn those are a hair
    # under five and ten.
    TURN_UNITS_WALKING = 5
    TURN_UNITS_RUNNING = 10

    # What the player starts with. A hundred of health and eight bullets, which is what the
    # original hands you at the top of a floor.
    START_HEALTH = 100
    START_AMMO = 8

    # HOW MANY PASSES A NOISE STANDS FOR: long enough for every guard on the floor to have
    # thought once, and no longer. Guards think on alternate passes, so that is two. See the note
    # on the noise in Player.
    HEARD_FOR = 2

    CEILING = VBlank::Graphics::Color.rgb(7, 7, 9)
    FLOOR_COLOR = VBlank::Graphics::Color.rgb(12, 11, 10)

    # +floors+ is every floor the cartridge holds.
    # +settings+ is what the menus set (Settings), or nil where there is no menu to turn the sound off.
    # +source+ is where the build's floor tables and pictures come from (Source).
    def initialize(build:, atlas:, floors:, things: nil, recordings: nil, bar_art: nil, gun_art: nil,
                   lettering: nil, settings: nil, armed_with: nil, ammo: nil, pacing: PACING, toughness: nil,
                   rare_scream_odds: GuardMind::RARE_SCREAM_ODDS, source: Source::BAKED)
      @rare_scream_odds = rare_scream_odds
      @floors = floors
      @source = source
      here = @floors.first_floor
      @b = build
      @layout = ScreenLayout.of(build)
      @wall_scale = self.class.wall_scale(@layout)
      @projected = !self.class.strip_turns(@layout).nil? # The original's projection, or strips SPREAD apart
      @atlas = atlas
      # HOW THE WORLD IS PACED: PACING, unless the builder asks for the other setting. The tests
      # of keeping time build both.
      @pacing = pacing
      # WHAT A NEW GAME PUTS IN YOUR HANDS, which is the original's pistol and eight rounds
      # unless the cartridge was built to hand you something else. A measuring and demoing dial
      # rather than a way to play: the moments worth looking at are the far ones, and reaching a
      # boss with the gun you would really have by then means playing eight floors first. See
      # Wolf3D.armed_with.
      @armed_with = armed_with || Weapons::STARTING
      @start_ammo = ammo || START_AMMO
      # THE FIRST FLOOR'S OWN MAP AND SCENERY, which a trimmed build reads for where play starts and
      # what a one-floor game has standing in it. A whole build reads both from its pack.
      @level = here.level
      @scenery = here.scenery
      # WHICH KINDS OF ENEMY THIS CARTRIDGE CAN MEET, over every floor of it — and so which
      # states, pictures and behaviour it ships. A cartridge with no dogs on any of its floors
      # emits nothing about dogs at all. A whole build (Holding) ships every kind.
      @behaviour = Behaviour.for(@floors.kinds, toughness: toughness)
      @things = things
      @recordings = recordings # where the sounds come from (Recordings), or nil for a silent build
      @bar_art = bar_art # Wolfenstein's own art for the bar, or nil to draw it plainly
      @gun_art = gun_art # ...and for the gun in your hands, or nil to hold one you cannot see
      @lettering = lettering # ...and the big letters between floors, or nil for the plain font
      @settings = settings
      declare
    end

    # WHICH FLOORS THIS CARTRIDGE HOLDS, so a menu can offer the episodes they make up.
    attr_reader :floors

    # Where the view and the bar go on this build's screen (ScreenLayout).
    attr_reader :layout

    # ...and whether the copy has the floor held at +slot+, which a whole build learns from its data
    # pack as the game runs (FloorTables#holds_floor?).
    def holds_floor?(slot) = @this_floor.tables.holds_floor?(slot)

    # ...and how tough the game is set, so the screen that asks can write the answer here, and the
    # guards that read it read it here.
    attr_accessor :difficulty

    # WHAT THE FLOOR BEING PLAYED HOLDS TO FIND, and which lever called the lift, for the screen at
    # the bottom of it (Tally). A part reads them here as it needs them, never a copy taken while
    # the game is set up, which would stay at the first floor's.
    attr_reader :kill_total, :secret_total, :treasure_total, :lift_secret

    # WHERE POINTS GO, for anything that hands them out.
    attr_reader :scoring

    # The player, for the table of high scores to read the score off.
    attr_reader :player

    # How each floor of the episode went, for the screen at the end of it.
    attr_reader :records

    # WHAT COMES AFTER GAME OVER, handed to the menus on a cartridge that has them: the score
    # table, where one with no menus begins another game with START.
    def hand_end_of_game_to_menus
      @lives.hand_end_of_game_to_menus
      @victory&.hand_end_of_game_to_menus
    end

    # WHAT STARTS PLAY: a new game, another life, the next floor. The menu begins a game through
    # it. See Playthrough for what each of those puts back, and in what order.
    attr_reader :playthrough

    # WHAT A SAVED GAME HOLDS, for the menu that saves one to hand to its save record. See
    # LastingState.
    attr_reader :lasting

    # Whether the game has ended, or nil where nothing can kill you. See {Lives#over}.
    def over = @lives.over

    # Whether an episode has been won, or nil on a cartridge where none can be. See {Victory#over}.
    def won = @victory&.over

    # 1 while BJ runs out of the castle, or nil on a cartridge with no such floor.
    def marching = @march&.running

    # THE FIVE STEPS PLAY STARTS WITH. The playthrough decides which of them each reason runs and
    # in what order; these are what each one does to this view and the parts of the game it holds.

    # A NEW GAME'S OWN COUNTS: three goes, and no episode won.
    def reset_game
      @lives.start_again
      @scoring.start_again
      @victory&.start_again
      @records.start_again
    end

    # A FRESH PLAYER: full health, the pistol and eight rounds, which is what the original's Died
    # hands you when you have a life left (wl_game.cpp) and what NewGame starts you with
    # (wl_main.cpp).
    def reset_player
      @player.health = START_HEALTH
      @player.ammo = @start_ammo
      @weapons.start_again
    end

    # POINT EVERY TABLE AT THIS FLOOR: where its slice of the map starts, and of the doors, the
    # walls that move, the guards and the pieces. Set once as a floor starts and read unchanged
    # while it is played.
    #
    # ONE ARM PER FLOOR, which looks extravagant and is the cheap way round. The alternative is
    # yet more tables — a first and a count per floor per kind of thing — read at run time. This
    # runs a handful of times in a whole game and never while anybody is playing, so the room it
    # takes in the cartridge buys a table read saved on every door, wall and lever for ever.
    def select_floor
      on_each_floor do |_floor, n|
        @this_floor.go_to(n)
        @guard_pool&.select_floor(n)
      end
      # ...and that moved the map which rooms are open is read out of, so the answer kept from
      # the floor before this one is about a different building. It matters on a floor started
      # AGAIN as well: shutting every door writes each one straight back to nought rather than
      # sliding it, so the doors never say they moved and nothing else here would notice.
      @rooms&.floor_started
    end

    # WHERE THE FLOOR STARTS YOU, and which way it points you.
    #
    # In the middle of the start cell, facing a quarter turn at a time clockwise from east. A whole
    # build reads both from the pack (FloorTables).
    def place_player
      tables = @this_floor.tables
      on_each_floor do |floor, n|
        @player.x = tables.fetch_floor_value(:start_x, n) { floor.level.start.x }.to_f + 0.5
        @player.y = tables.fetch_floor_value(:start_y, n) { floor.level.start.y }.to_f + 0.5
        @player.angle = tables.fetch_floor_value(:start_turns, n) { facing_angle(floor.level.start.facing) / QUARTER } * QUARTER
      end
    end

    # EVERYTHING THE FLOOR HOLDS THAT CHANGES, put back the way it was built: every door, every
    # wall that slides, every key still lying about, everything picked up, and every guard. The
    # keys you carry go too, and the floor's counts of what you found.
    #
    # WHAT YOU CARRY IS NOT PART OF IT. In the original, finishing a floor takes your keys and
    # leaves the rest of you alone (wl_game.cpp, GameLoop's ex_completed branch): health,
    # ammunition and guns go down the lift with you. See #reset_player.
    #
    # Everything here had its starting value applied once at boot, by the declaration that made
    # it. This is the same values written a second time — which is why the ones that are worked
    # out rather than written down (where each guard stands) are read from one place by both.
    def reset_floor
      @player.keys = 0
      @records.start_floor
      # ...and none of the floor has been found yet, which is what makes these a share of it.
      @player.kills = 0
      @player.secrets = 0
      @player.treasures = 0
      # ...and how much there is to find on it. The kill total is counted as the guards stand up.
      tables = @this_floor.tables
      on_each_floor do |_floor, n|
        @secret_total = tables.fetch_floor_value(:pushwalls, n)
        @treasure_total = tables.fetch_floor_value(:treasure, n) { @pickups.treasure_total(n) }
      end
      # The lever comes back up and the lift forgets it was ever called.
      if lifts?
        @pulled = -1
        @lift_secret = 0
        @lift_wait = 0
      end
      shut_every_door
      put_secret_walls_back
      @pickups&.restore_pieces
      if @guard_pool
        @guard_pool.refill
        @kill_total = @guard_pool.kill_total
        @player.kills += @guard_pool.killed_at_start
      end
      @mind&.thrown&.clear
      @cam&.start_again
      @march&.start_again
      @flash.finish
      @dying&.start_again
    end

    # WHAT PACES THE WORLD, and it is a real choice with no free answer.
    #
    # :by_the_frame — everything moves once for each frame that really went by, so the world
    #   keeps real time however heavy the frame is. That is what the original does (it moves you
    #   `BASEMOVE * MOVESCALE * tics`, where tics is how long the last frame took). What it costs
    #   is that a game running at half the frame rate moves in double steps.
    # :by_the_pass — everything moves once per pass of the game loop, so a game too heavy for a
    #   frame runs in slow motion: smooth, uniform, and at the wrong speed.
    #
    # ON A GAME THAT KEEPS UP THE TWO ARE THE SAME THING, exactly — a pass IS a frame — so this
    # only means anything while the frame is over budget, which this one still is.
    #
    # WHY IT IS SET TO THE PASS. Choppiness is the world's speed times how long a pass takes, so
    # at a fixed frame rate there is no setting that is both smooth and the right speed; the two
    # above are the ends of one dial. Measured, a pass here takes two frames, so pacing by the
    # frame turns a six-unit turn step into 8.4 degrees between one picture and the next where
    # the original delivers 4.2. TURNING is what a player feels that in, because a turn moves
    # every pixel on the screen and because turning is aiming: what you can hit is decided by the
    # smallest turn the game will make. Played on hardware it reads as the aim being coarse, and
    # slow motion is the better of the two faults until the frame fits.
    #
    # THAT HOLDS WITH A PASS NEAR ONE FRAME TOO. Beside a wall, or as a door opens onto a room, a pass
    # runs a little over one, and the two cartridges played side by side there: the slowdown of this
    # setting feels better than the choppy steps of the other.
    #
    # So this is a note about the frame rate rather than about pacing. Get a pass under a frame
    # and the dial has one setting.
    PACING = :by_the_pass

    # One pass of the game loop: what happens, and then what you see of it.
    def update
      play
      draw
    end

    # WHAT A PRESS DOES, plus — while the world is paced by the pass — what moves.
    #
    # A PRESS IS ALWAYS HERE whichever way the world is paced, because a button read on its edge
    # has to be read once per press. Move the trigger onto the clock and one pull of it fires a
    # bullet for every frame a late pass answered for.
    #
    # A DEAD PLAYER DOES NOT SHOOT, which is the whole of dying until there is a screen to say
    # so. The guards go on about their business around the body, which is what the original does
    # too while the death is playing out.
    #
    # PULLING THE LEVER STOPS ALL OF IT, until the screen between two floors has been pressed on
    # from. The lift's wait, and then that screen, are the only things a pass does. The original
    # waits for the lift's sound inside the code that pulled the lever (wl_agent.cpp, Cmd_Use), so
    # nothing else in the game runs, and nobody can shoot you on your way out. See Tally.
    #
    # SO DOES THE DEATH CAM, for as long as it holds the picture.
    #
    # THE FLASH RUNS OUT WHATEVER ELSE IS HAPPENING, or it would hang over a stopped world.
    def play
      @flash.update
      @sounds.update
      return play_on unless @cam

      if @cam.holding == 1
        @cam.update
      else
        play_on
      end
    end

    def play_on
      return take_turn unless @tally

      if @tally.showing == 1
        @tally.update
      elsif @lift_wait > 0
        @b.call :run_lift
      else
        take_turn
      end
    end

    def take_turn
      @b.call :step_world if @pacing == :by_the_pass
      if in_control
        @b.call :open_door
        @b.call :fire_weapon
      end
    end

    # Is the game still the player's to play? Not once something has killed you, and not once
    # you have walked out of the episode — winning stops the world exactly as dying does, so the
    # last picture of the game is what the words sit over.
    def still_playing
      alive = @dying ? @dying.alive : (@player.health > 0)
      return alive unless @victory

      @march ? alive & (@victory.over == 0) & (@march.running == 0) : alive & (@victory.over == 0)
    end

    # ...and is it yours to steer? Not while the death cam is watching him fall: the world goes on
    # moving, and you are what is looking at it.
    def in_control
      @cam ? still_playing & (@cam.stage == DeathCam::NOT_RUNNING) : still_playing
    end

    # EVERYTHING THAT MOVES, in one place so that where it is CALLED FROM is the only thing that
    # decides how the world is paced. See PACING.
    #
    # A DEAD PLAYER'S WORLD STOPS. Once something has killed you, none of this runs — not the
    # walking, not the doors, not the guards. The death has its own short story to tell (turn
    # toward what killed you, then the view goes red) and it tells it over a still world, which
    # is what the original does and is also what makes it affordable: the eighty rays a normal
    # frame spends nearly all of itself on are simply not cast.
    def move_world
      walk if in_control
      @records.tick if in_control
      @dying&.turn
      @march&.update

      if @standing
        # Which way the eye points, worked out once a move: the shot needs it and so does
        # everything the view draws standing in the room.
        @player.cos = @sin[@player.angle + QUARTER]
        @player.sin = @sin[@player.angle]
      end
      # WHICH ROOMS ARE OPEN TO THE PLAYER, worked out before anybody thinks and once for all of
      # them — the answer is the same for every guard on the floor, and it is what most of them
      # are about to be told they need not think at all.
      @rooms.refresh if still_playing if @rooms
      @mind.update if still_playing if @mind
      @mind.thrown.update if still_playing if @mind&.thrown
    end

    # ...and the other way of pacing it: once for each frame that really passed, so the world
    # keeps real time however long the picture took.
    #
    # A LONG FRAME CANNOT PUT YOU THROUGH A WALL this way, and by construction rather than by a
    # rule. The original multiplies its step by how late it is, so it needs a cap (MAXTICS) to
    # stop a big step straddling a wall between one collision test and the next. This runs the
    # ordinary step AGAIN instead — each one with its own collision test — so there is no big
    # step to guard. (The framework caps the catch-up anyway, so a very late pass is never asked
    # to replay half a second.)
    def declare_clock
      return unless @pacing == :by_the_frame

      @b.once_a_frame(:step_world_by_frame) do
        move_world_unless_held
      end
    end

    def move_world_unless_held
      return move_world unless @tally || @cam

      if @tally.nil? || (@tally.showing == 0 && @lift_wait == 0)
        move_world if @cam.nil? || @cam.holding == 0
      end
    end

    # THE WEAPON RUNS ITSELF and says when it acted; what a shot does to a MAN is the guards'
    # business, and this is the one line where the two meet. See Weapons for the cycle — the
    # short of it is that a pistol takes four stages to fire one round, so tapping faster does
    # nothing, and the two automatics repeat from inside the cycle while the button is held.
    # THE NOISE THE LAST SHOT MADE RUNS DOWN HERE, on the way to making another, and where it
    # happens is the whole of what decides who hears it.
    #
    # The original clears its flag at the top of the loop and then thinks for the PLAYER FIRST
    # and the guards after, so a shot is heard in the tic it is fired. This game takes its turn
    # the other way round — the guards think inside move_world, and the trigger is read here,
    # after them, because a button read on its edge has to stay on the pass (see PACING). So the
    # count comes down after the guards have had their look at it and before the trigger can top
    # it up again, and a shot is heard on the pass AFTER it is fired. That is a thirtieth of a
    # second against a reaction time of up to a whole one.
    def fire
      @player.noise -= 1 if @player.noise > 0
      @weapons.update
      return unless @mind

      if @weapons.acted
        @mind.shoot(with_knife: @weapons.in_hand == Weapons::KNIFE)
      end
    end

    # ...and what the player sees of it: the room, a wall column per strip, then whatever is
    # standing in the room, which has to go last so it can be put behind the walls. Then the
    # status bar, which is outside the view and so is not held to it.
    #
    # THE VIEW IS DRAWN INSIDE ITS OWN ROWS rather than over the whole screen with the bar
    # painted on top afterwards, and that is worth its one line. A wall you are close to is
    # drawn taller than the screen — that is what perspective says and the renderer no longer
    # argues with it — so without this the rows under the bar are worked out, written, and then
    # covered. Measured over a floor of the real game, one row in twelve.
    # ONCE THE VIEW STARTS GOING RED IT IS NOT REDRAWN. The dots are added to the picture that is
    # already there, so anything painting over it would rub them out — and the whole of what the
    # fizzle costs is affordable precisely because none of this is being done underneath it.
    def draw
      return draw_this_floor unless @cam

      if @cam.showing_words == 1
        @b.call :show_replay_words
      elsif @cam.fizzling
        @cam.scatter_dots
      else
        draw_this_floor
      end
    end

    def draw_this_floor
      return draw_game unless @tally

      if @tally.showing == 1
        @b.call :end_floor
      else
        draw_game
      end
    end

    def draw_game
      return draw_frame unless @dying

      draw_frame if @dying.world_shown
      @dying.draw
      # ...and, once that has finished, whether there is another go in you — and if there is not,
      # the words over the red it left.
      @lives.update
    end

    # The world, and over it the words of a won episode if there are any. They go here rather
    # than beside the death's because a victory is drawn over the LAST PICTURE OF THE GAME
    # rather than over a red screen, so it has to come after everything that paints one.
    def draw_frame
      draw_world
      @victory&.update
    end

    def draw_world
      @border&.draw
      @b.call :draw_view
      @bar.draw
    end

    # WHETHER THE SCREEN BETWEEN TWO FLOORS IS UP, or nil on a cartridge with no lift to reach it
    # by. The menus read it, because START does not pause a game that has stopped for it.
    def between_floors = @tally&.showing

    # HOW FAR THROUGH THE DEATH CAM IT IS, nought while it is not running, or nil on a cartridge with
    # no boss to run it. START opens no menu over it.
    def watching = @cam&.stage

    # A MENU OPENS OVER A CLEAN PICTURE. Its colours are the same table a flash has tinted.
    def finish_flash = @flash.finish

    # HOW FAR THROUGH A DEATH YOU ARE, nought while you are alive, or nil where nothing can kill
    # you. The menus read this too. See {Dying#state}.
    def dying = @dying&.state

    # A SCREEN THAT IS NOT THE GAME HAS BEEN UP. The view repaints itself every pass, so the bar,
    # and the frame round a view smaller than the screen, are what is left to put back.
    def painted_over
      @border&.painted_over
      @bar.painted_over
    end

    # A screen drawn over the view and its frame, but not the bar, has been up: the screen between
    # floors, or the death cam's words. The frame is painted again.
    def repaint_border = @border&.painted_over

    # The bar alone, under a screen that leaves it showing as the original's does: the screen that
    # says you won is drawn over the view only (wl_inter.cpp, Victory, clears 320 by 160).
    def draw_bar = @bar.draw

    private

    def declare
      b = @b
      # FIRST, because everything a saved game holds is declared through it, here and in every
      # part this view builds.
      @lasting = LastingState.new(build: b)
      @sin = b.table :sin, (0...TURN).map { |a| Math.sin(a * 2 * Math::PI / TURN) }
      # Each strip's angle from the middle, with the original's projection. See "Two projections".
      @strip_turn = b.table :strip_turn, self.class.strip_turns(@layout) if @projected

      # One over the sine, which is what the walk below needs: how far along a ray it is from
      # one grid line to the next. Worked out here once for every angle rather than divided
      # for every strip of every frame — dividing two numbers that hold a fraction is the
      # dearest arithmetic there is, and reading a table is a fraction of it.
      #
      # INVERTED FROM THE SINE THE GAME WILL ACTUALLY READ, not from the true one. A table
      # holds a number to a fixed number of places, so the sine the walk uses is a hair off
      # the real sine — and if this were the true reciprocal the two would not quite cancel,
      # which shows up as a flat wall whose top edge wanders by a pixel.
      @reach = b.table :reach, (0...TURN).map { |a|
        toward = round_as_table(Math.sin(a * 2 * Math::PI / TURN)).abs
        toward > (1.0 / FAR) ? 1.0 / toward : FAR
      }

      # THE FLOOR BEING PLAYED: the map, what stops a foot, and where its slice of every table
      # begins. The guards' own slices are kept with them, in GuardPool.
      tables = @source.floor_tables(b, floors: @floors, wall_picture: ->(code) { wall_picture(code) })
      @this_floor = ThisFloor.new(build: b, floors: @floors, tables: tables)

      # How far open each door is: 0 is shut, 1 is out of the way. A door is only ever moving
      # toward one or the other, so this one number is its whole state, and the count beside it
      # is how long it still has to stand open.
      # SIZED FOR THE WORST FLOOR, not for all of them added together, because only one floor is
      # ever being played. Every list below is the state of the floor under your feet.
      @open = @lasting.list :door_open, capacity: @floors.room_for(:doors), holds: 0.0
      @linger = @lasting.list :door_linger, capacity: @floors.room_for(:doors), width: :half

      # Which picture each door wears, worked out while building — a door's panel does not
      # turn, so unlike a wall it needs no choosing as the game runs.
      #
      # ...and every floor's doors end to end, reached by adding where this floor's start. That
      # is the shape of every table from here down.
      @door_picture = tables.declare_items(:door_picture, width: :byte) { |f| door_pictures(f) }
      @door_across = tables.declare_items(:door_across, width: :byte) { |f| f.doors.doors.map(&:across) }
      # Which key each door wants, as the bit the player carries. Nought wants none.
      @door_lock = tables.declare_items(:door_lock, width: :byte) do |f|
        f.doors.doors.map { |d| KEY_BITS[d.lock] || 0 }
      end

      # A push wall: where it started, what it is made of, and — as the game runs — which way
      # it was shoved, how far it has got, and how long until its next cell.
      #
      # WHERE IT STARTED IS A CELL OF ITS OWN FLOOR, with nothing added, because it is compared
      # against cells the game works out while playing that floor and those are local too.
      @push_home = tables.declare_items(:push_home) { |f| f.pushwalls.homes }
      @push_face = tables.declare_items(:push_face, width: :byte) { |f| push_pictures(f) }
      # A BYTE EACH, which a saved game is the reason for: a step is one row of a map at most.
      @push_step = @lasting.list :push_step, capacity: @floors.room_for(:pushwalls), width: :byte
      @push_gone = @lasting.list :push_gone, capacity: @floors.room_for(:pushwalls), width: :byte
      @push_wait = @lasting.list :push_wait, capacity: @floors.room_for(:pushwalls), width: :byte

      # THE LIFT, as three numbers, and all three are one-per-game rather than one-per-lift
      # because a floor ends the first time anybody pulls anything: there is never a second lift
      # on its way.
      #
      # WHICH CELL holds the lever that was pulled, so the walk can give that one cell the pulled
      # picture and leave the car's other levers alone. Minus one for none, because nought is a
      # real cell.
      @pulled = -1
      @lasting.keep @pulled
      # ...WHETHER IT WAS THE SECRET LIFT, which is a different question and is the one that
      # decides where you come out. Read off where the player was standing, not off the lever.
      @lift_secret = 0
      @lasting.keep @lift_secret
      # ...and HOW LONG until the floor ends.
      @lift_wait = 0
      @lasting.keep @lift_wait
      declare_exit

      @pictures = @source.view_pictures(b)
      @pictures.declare_walls(@atlas)

      # THE PLAYER, all of them at once, handed whole to everything below that touches them.
      # A whole build does not know where the first floor starts until the pack is read, so it
      # starts the player nowhere and puts them down at power-on (below).
      tables = @this_floor.tables
      @player = Player.declare(build: b, lasting: @lasting,
                               x: tables.floor_value_while_building(:start_x, 0) { start_x } || 0.0,
                               y: tables.floor_value_while_building(:start_y, 0) { start_y } || 0.0,
                               angle: tables.floor_value_while_building(:start_turns, 0) { start_view } || 0,
                               ammo: @start_ammo,
                               looks: anything_stands_anywhere?)

      # WHAT STARTS PLAY, and which floor is being played. Its steps are this view's own (see
      # #reset_game and the four after it), and it writes them into routine bodies, which the
      # framework builds only after this whole block has run. So it can be made here, before the
      # parts those steps reach.
      @playthrough = Playthrough.new(build: b, floors: @floors, player: @player, world: self,
                                     lasting: @lasting)
      # ...and the player put down where the first floor starts, at power-on, where the build could
      # not start them there (above).
      place_player if tables.floor_value_while_building(:start_x, 0) { start_x }.nil?

      # HOW TOUGH YOU SAID YOU WERE, and it lives with the world rather than with the screen
      # that asks it, because two things in the world read it: which guards stand up when a
      # floor starts, and what a shot takes off you. The screen only writes it.
      #
      # A cartridge with no menu to ask on plays at the setting the original's own menu opens
      # on, so the guards a test cartridge stands up are the guards a player gets by pressing
      # the button twice.
      @difficulty = Guards.number_of(Guards::DEFAULT_DIFFICULTY)
      @lasting.keep @difficulty

      # THE FLASH BEFORE WHAT SETS IT OFF OR PUTS IT AWAY: a pickup, a hit, a death.
      @flash = ScreenFlash.new(build: b)

      # THE SOUNDS COME BEFORE ANYTHING THAT MAKES ONE: a death, a guard shouting, a gun.
      @sounds = Sounds.new(build: b, recordings: @recordings, settings: @settings, kinds: @behaviour.kinds.map(&:name))

      # DYING AND THE GOES YOU GET COME FIRST, because what stands in the level reaches both: the
      # guard who lands the last shot sets the death off, and a thing you pick up can hand you
      # another go.
      declare_dying
      @lives = Lives.new(build: b, playthrough: @playthrough, dying: @dying, lasting: @lasting, sounds: @sounds)
      @scoring = Scoring.new(build: b, player: @player, lives: @lives, lasting: @lasting)
      @records = FloorRecords.new(build: b, lasting: @lasting)
      # ...and the other way a game stops, which is winning it. Only on a cartridge holding a
      # floor you can walk out of, which is a boss floor — see Level::EXIT.
      @victory = Victory.new(build: b, lives: @lives, lasting: @lasting) if any_episode_can_end?

      # ...then the guards, then what is lying on the floor (which every floor has whether
      # anything DRAWS it or not — a level with a locked door has a key on it), then the guards'
      # minds, and last the drawing. Each needs the one before it; see each for why.
      # The gun in your hands goes before the things lying on the floor, because two of those ARE
      # guns.
      @weapons = Weapons.new(build: b, player: @player, atlas: @gun_art, sounds: @sounds,
                             starting: @armed_with, lasting: @lasting, pictures: @pictures)
      # ...and before both of them, because a guard asks it whether to think and every piece of
      # scenery asks it whether to be looked at.
      declare_rooms
      declare_guards
      declare_pickups
      declare_floor_totals
      # ...which is what the screen at the bottom of a lift reads.
      declare_tally if lifts?
      # ...and the other picture written in the big lettering, which a boss falling sets off.
      declare_death_cam
      declare_guard_minds
      @cam&.works_with(@mind)
      declare_standing
      declare_scratch

      # Every door starts shut, and a list starts empty — so it needs its slots before anything
      # can reach one by number. Enough for the busiest floor, since that is what the lists hold.
      @floors.room_for(:doors).times do
        @open << 0.0
        @linger << 0
      end
      @floors.room_for(:pushwalls).times do
        @push_step << 0
        @push_gone << 0
        @push_wait << 0
      end
      declare_bar
      declare_view
      declare_pass_routines
      declare_clock
    end

    # WHAT A PASS OF THE GAME DOES, AS ROUTINES RATHER THAN AS ONE BLOCK — the same reason
    # `draw_view` is three routines and not one, one level up.
    #
    # The placement chooser can only ever take a WHOLE routine into the console's quick memory,
    # and a scene's body is a routine: everything the frame does, emitted inline, in one piece.
    # Measured on a two-episode cartridge that came to 22.5K against about 8K free when its turn
    # came, so it missed — and missing means the WHOLE frame runs from the cartridge at about
    # two and a third times the cost. Nothing else in the frame mattered next to that: with the
    # rays cut by three AND the guards' minds removed entirely AND the room-visibility pass with
    # them, the measured frame did not move.
    #
    # Split, each part is offered the memory on its own merits and whatever fits gets it. The
    # cuts are along what a pass actually is — the world takes a step, the player acts, the lift
    # runs — so each is a thing with a name rather than an arbitrary slice of a block.
    def declare_pass_routines
      @b.func(:step_world) { move_world } if @pacing == :by_the_pass
      # ...and the two the player does, which are read on their button's EDGE and so belong on
      # the pass whatever paces the world (see PACING). One routine each, because the two are
      # nothing like the same size — shoving a door open is a few tests where the gun is a
      # four-stage cycle with a different answer per weapon — and one routine for both would
      # make the small one wait on room for the big one.
      @b.func(:open_door) { open_door }
      declare_door_movement unless @floors.no_floor_has?(:doors)
      @b.func(:fire_weapon) { fire }
      @b.func(:run_lift) { run_lift } if lifts?
    end

    # DRAWING THE VIEW IS A ROUTINE, and the reason is about SIZE rather than about tidiness.
    #
    # The console keeps 32K of quick memory where code runs about two and a half times faster,
    # and the framework fills it with the routines a frame spends its time in. Written straight
    # into the game loop, everything below is part of one enormous block — the whole loop body,
    # emitted inline — and a block that big is offered less of the memory than it needs, so it
    # misses and the WHOLE FRAME runs from the cartridge at a third of the speed. Measured: 23K
    # wanted against 20.6K offered, and freeing 17K elsewhere did not move the offer by a byte.
    #
    # As a routine it is placed or not on its own, and what it leaves behind in the loop is small
    # enough to be placed too. `rom.explain` lists what was kept and what just missed, which is
    # the only way to see any of this from outside.
    #
    # THE CLIP IS INSIDE THE ROUTINE, not around the call, and it has to be: a routine is built
    # once for wherever it is called from, so it cannot carry a caller's clipping with it.
    # THE VIEW IS THREE ROUTINES, NOT ONE, and the split is about the console's quick memory
    # rather than about tidiness. There is 32K of it, the game wants more, and the placement
    # chooser can only ever take a WHOLE routine — so one enormous block is all-or-nothing,
    # where three are placed on their own merits and whatever fits gets the memory. Written as
    # one, this was eleven and a half K asking for a space no cartridge of more than one floor
    # can offer it, and the build died rather than producing a slower game.
    #
    # EACH CARRIES ITS OWN EDGES. A routine is built once for wherever it is called from, so it
    # cannot pick up a caller's clip — which is why the block that holds drawing to the view
    # goes INSIDE each of them rather than around the calls. The same reason
    # `draw_standing_thing` has carried its own since there were things to stand in a room.
    def declare_view
      # THE WALLS, which is the loop the frame really goes into: eighty rays and eighty
      # stretched columns. Insisted on, because if only one thing gets the quick memory this
      # is the one to have there.
      @b.func(:cast_walls, fast: true) do
        l = @layout
        @b.inside l.view_x, l.view_y, l.view_w, l.view_h do
          # THE CEILING AND THE FLOOR, PAINTED WHOLE AND THEN PAINTED OVER. Every wall column
          # below covers part of this, so much of these two fills never reaches the player.
          # Filling only what each strip leaves bare — the obvious saving — was written and
          # measured, drew pixel for pixel the same view, and is SLOWER: about twice what these
          # two cost, for half the pixels.
          #
          # THE REASON IS THE SHAPE RATHER THAN THE PIXEL COUNT, and it is why nobody should try
          # it again. These two are full-width, so each is one unbroken run of memory — the top
          # half of the view is 240 pixels a row with nothing between one row and the next — and
          # a copying engine fills a run like that in a single transfer while the processor sits
          # frozen. A four-pixel strip is not a run at all: its rows lie 240 pixels apart, so
          # filling one means walking down the screen a row at a time with an address to work out
          # for each, and a rect that narrow costs the same per row as one four times as wide
          # because almost none of that is the pixels (see Buffered#emit_row_address_setup).
          # Sixty strips is sixty times the rows for half the pixels, and rows are what is paid.
          #
          # WHAT THEY ARE WORTH, measured over a full turn on the first floor: about a fourteenth
          # of a pass, nearly all of it the processor waiting on the copying engine rather than
          # executing. That is also the ceiling on the whole idea — a cartridge built with these
          # two lines simply deleted is only that much faster — so there is nothing here worth a
          # second attempt.
          @b.fill_rect l.view_x, l.view_y, l.view_w, l.horizon, CEILING
          @b.fill_rect l.view_x, l.view_y + l.horizon, l.view_w, l.view_h - l.horizon, FLOOR_COLOR
          place_eye
          @b.repeat(l.strips) { |col| cast(col) }
        end
      end

      # ...then everything standing among them, which sorts itself furthest-first and draws
      # through routines that carry their own edges, so this one needs none of its own.
      @b.func(:draw_standing) { @standing.draw } if @standing

      @b.func(:draw_view) do
        @b.call :cast_walls
        @b.call :draw_standing if @standing
        # ...and the gun last, over everything: its own routine carries its own edges, and it
        # needs none of the view's anyway — nothing it draws can leave the view.
        draw_player_weapon
      end
    end

    # WHERE THE EYE STANDS, worked out once for the whole view.
    #
    # A ray needs three things about the player before it can take a single step: which cell they
    # are standing in, how far through that cell they are, and how far it is from there to the far
    # side. None of the three can differ from one ray to the next — the player cannot move while
    # their own view is being drawn — so all sixty rays were working out the same answers, in the
    # long way round: turning the position into a cell number, then turning that cell number back
    # into a fraction to subtract it again.
    #
    # The angle joins them for the same reason. Each ray's angle is the one before it plus the
    # spacing, so the loop carries it along and adds the spacing at the end of a pass, rather than
    # multiplying the column number out and taking half the view off it every time.
    def place_eye
      @eyex = @player.x.to_i
      @eyey = @player.y.to_i
      @eye_cell = (@eyey * @this_floor.width) + @eyex
      @fracx = @player.x - @eyex.to_f
      @fracy = @player.y - @eyey.to_f
      @backx = 1.0 - @fracx
      @backy = 1.0 - @fracy
      # The first ray points at the left edge of the view, half the fan round from where the
      # player is looking.
      @ang = @player.angle
      @ang -= (@layout.strips - 1) * SPREAD / 2 unless @projected
    end

    # THE GUN GOES WHEN YOU DO, which is the original's own behaviour: dying puts the weapon
    # down before the screen turns red, so what the player watches is the room they died in and
    # not a pistol floating over it.
    #
    # AND NOT WHILE THE DEATH CAM WATCHES. You are not there, so the gun is not, and on the replay
    # the banner flashes where it would be (DrawPlayerWeapon, wl_draw.cpp).
    def draw_player_weapon
      return @weapons.draw if @dying.nil?

      if @cam.nil? || @cam.stage <= DeathCam::FIRST_HOLD
        @weapons.draw if still_playing
      elsif @cam.banner_is_up
        @standing.draw_death_cam_banner
      end
    end

    # WHERE THE LEVEL PUTS YOU, in one place because it is wanted twice: once to start with, and
    # again every time the floor is started over. The angle table runs clockwise from east.
    def start_x = @level.start.x + 0.5
    def start_y = @level.start.y + 0.5
    def start_view = facing_angle(@level.start.facing)

    def declare_bar
      @border = PlayBorder.new(build: @b) if @layout.framed?
      @bar = StatusBar.new(build: @b, top: @layout.bar_top, art: @bar_art, player: @player,
                           lives: @lives, weapons: @weapons, source: @source)
    end

    # WORKING ROOM. Every one of these is scratch — set, read and finished with inside a single
    # step of a single frame — so they are grouped by the job that uses them rather than listed
    # in one heap, and each group says which kind of number it holds.
    #
    # A variable holds whole numbers unless it is declared with a fraction, so the split is not
    # a tidiness: it is the difference between a cell number and a place inside a cell.
    def declare_scratch
      # WHERE THE EYE STANDS, which every ray needs and none of them can change: the cell
      # the player is in, how far through it they are, and how far it is to the far side. Worked
      # out once at the top of the view instead of sixty times inside it. See #place_eye.
      @eye_cell = 0
      @eyex = 0
      @eyey = 0
      @fracx = 0.0
      @fracy = 0.0
      @backx = 0.0
      @backy = 0.0

      # THE RAY WALK. Where it points, how far along it from one grid line to the next, which
      # cell it is in, and what it met.
      @ang = 0
      @dx = 0.0
      @dy = 0.0
      @deltax = 0.0
      @deltay = 0.0
      @sidex = 0.0
      @sidey = 0.0
      @stepmx = 0
      @stepmy = 0
      @walked = 0
      @cell = 0
      @side = 0
      @hit = 0
      @dist = 0.0
      @depth = 0.0

      # The strip it draws.
      @wall = 0
      @isdoor = 0
      @wallx = 0.0
      @colh = 0
      @top = 0

      # A doorway along the ray.
      @door = 0
      @mid = 0.0
      @edge = 0
      @slid = 0.0

      # A push wall along the ray or under a foot.
      @push = 0
      @pcell = 0

      # THE PLAYER'S FEET: where a step would land, what is under them, and whether it may.
      @stepx = 0.0
      @stepy = 0.0
      @nx = 0.0
      @ny = 0.0
      @spot = 0
      @foot = 0
      @can = 0
      @here = 0

      # The use button. +slot+ is shared by the doors, the walls that move and the feet — each
      # is picked up and put down inside one step, so one is enough.
      @ahead = 0
      @want = 0
      @across = 0.0
      @along = 0.0
      @slot = 0

      # The doors and walls that move, each frame.
      @wait = 0
      @gone = 0
      @swing = 0.0
    end

    # How long the lever stands pulled. The original plays the lift's own recording and then
    # waits for it to finish, so the recording IS the pause and the number is read off it here
    # rather than chosen. A copy of the game without that recording, which reads nought here, falls
    # back to LIFT_WAIT (#pull_lever); a whole build learns which as it plays.
    def lift_wait_frames = @sounds ? @sounds.level_done_frames : 0

    # Every floor's share of one kind of thing, end to end, in the order the floors are played.
    # Where a floor's own share begins is `Floors#first_of`, and the two must agree — so both
    # walk the floors in the same order and neither is written twice.
    def over_floors(&) = @floors.flat_map(&)

    # Can any floor on this cartridge be walked out of? Only a boss floor can — see Level::EXIT
    # — so nearly every cartridge builds none of the winning at all.
    def any_floor_has_exit? = !@floors.no_floor_has?(:exits)

    # ...and can an episode be won at all, by that or by a boss whose fall ends it?
    def any_episode_can_end? = any_floor_has_exit? || @behaviour.any?(:cam)

    # WHAT STANDS IN THE LEVEL, and it is a piece of work of its own: the guards, the scenery,
    # and the one way both of them get on the screen. All this end has to do is bring them into
    # being in the right order and hand over what they need — and the order is a real one, so it
    # is set out where they are declared rather than left to be worked out from here.
    def declare_standing
      return unless anything_stands_anywhere?

      declare_march
      @standing = Billboards.new(build: @b, things: @things, scenery: @scenery, march: @march,
                                 floors: (@floors if @floors.count > 1), this_floor: @this_floor,
                                 rooms: @rooms, piece_room: declare_piece_rooms,
                                 pool: @guard_pool&.pool, mind: @mind,
                                 pickups: @pickups, player: @player, pictures: @pictures)
    end

    # BJ'S RUN, where his pictures are on the cartridge. See VictoryMarch.
    def declare_march
      return unless @victory && @things&.position_of(VictoryMarch::FIRST_PICTURE)

      @march = VictoryMarch.new(build: @b, player: @player, victory: @victory, things: @things, sounds: @sounds)
    end

    # WHICH ROOM EACH PIECE OF SCENERY STANDS IN, worked out while building because a lamp does not
    # move. One byte each, every floor end to end like everything else, so the walk over them can
    # ask whether a piece is even worth looking at before it works out where on the screen it goes.
    # Read by the piece's number, so it lies where the pieces do (FloorTables).
    def declare_piece_rooms
      return nil if @rooms.nil?

      @this_floor.tables.declare_items(:thing_room, slot: :piece_room, width: :byte) do |floor|
        (floor.scenery&.pieces || []).map do |piece|
          (floor.level.area(piece.x, piece.y)&.+(1)) || Rooms::NOWHERE
        end
      end
    end

    # Does anything stand in ANY floor the cartridge holds? A game with nothing anywhere pays for
    # none of the drawing that puts things in rooms.
    def anything_stands_anywhere? = !@floors.no_floor_has?(:pieces) || !@floors.no_floor_has?(:guards)

    # DYING NEEDS SOMETHING THAT CAN KILL YOU, so a floor with no guards on it declares none of
    # this and pays for none of it.
    def declare_dying
      return if @floors.no_floor_has?(:guards)

      @dying = Dying.new(build: @b, player: @player, sines: @sin, lasting: @lasting, flash: @flash, sounds: @sounds)
    end

    # THINGS ON THE FLOOR YOU PICK UP BY WALKING OVER THEM. It sits between the guards and their
    # minds, and that is the whole of why the three are declared apart: a clip is kept as a field
    # of the guard who dropped it, so this needs the pool — and a guard's mind is what tells it he
    # has fallen, so the mind needs this.
    #
    # It reads the floor for itself where no scenery was handed over. A game built without drawing
    # still has keys lying on it, and the tests of the locked doors are exactly that game.
    def declare_pickups
      @pickups = Pickups.new(build: @b, floors: @floors, pool: @guard_pool&.pool, lives: @lives,
                             weapons: @weapons, lasting: @lasting, flash: @flash, scoring: @scoring,
                             this_floor: @this_floor, player: @player, sounds: @sounds)
    end

    # HOW MUCH THERE IS TO FIND ON THE FLOOR BEING PLAYED: the men to kill, the walls that slide
    # and the treasures, which the counts of what has been found are a share of.
    #
    # COUNTED AFRESH AS EACH FLOOR IS SET UP, the way the original counts them: SetupGameLevel
    # zeroes all three, then ScanInfoPlane adds one for each wall that slides, SpawnStatic one for
    # each treasure and each Spawn one for each man (wl_game.cpp, wl_act1.cpp, wl_act2.cpp). So
    # the kill total is the men THIS game stood up, and a man who only turns up on a harder
    # setting is not one of them. See #reset_floor and GuardPool#refill.
    #
    # A SAVED GAME KEEPS THEM, and loading one does not count them again: every one of those adds
    # in the original sits behind `if (!loadedgame)`. They start at the first floor's, because at
    # power-on the game simply begins there with nothing having set it up.
    def declare_floor_totals
      first = @floors.first_floor
      tables = @this_floor.tables
      # `var`s, set from the first floor's numbers at power-on: a pack gives those numbers from a
      # table as the game runs, and a save keeps a variable, not a table read.
      @kill_total = @b.var(:kill_total, tables.fetch_floor_value(:kills, 0) do
        first.guards&.to_kill(Guards::DEFAULT_DIFFICULTY) || 0
      end)
      @secret_total = @b.var(:secret_total, tables.fetch_floor_value(:pushwalls, 0))
      @treasure_total = @b.var(:treasure_total, tables.fetch_floor_value(:treasure, 0) { @pickups.treasure_total(0) })
      @lasting.keep @kill_total, @secret_total, @treasure_total
    end

    # THE SCREEN AT THE BOTTOM OF THE LIFT, and the bar stays under it as it does in the original.
    # A routine, because this picture costs nothing in a frame that matters and the game loop
    # keeps its quick memory for the ones that do.
    def declare_tally
      @tally = Tally.new(build: @b, player: @player, scoring: @scoring, view: self, floors: @floors, records: @records,
                         playthrough: @playthrough, lettering: big_lettering, sounds: @sounds)
      @b.func(:end_floor, fast: false) do
        @tally.draw
        @bar.draw
      end
    end

    # THE DEATH CAM, on a cartridge holding a boss whose fall ends the episode.
    def declare_death_cam
      return unless @behaviour.any?(:cam)

      @cam = DeathCam.new(build: @b, player: @player, sines: @sin, victory: @victory, lettering: big_lettering, view: self,
                          lasting: @lasting)
      @b.func(:show_replay_words, fast: false) do
        @cam.draw
        @bar.draw
      end
    end

    # One set of the big letters for all that are written in them, holding what those write.
    public def big_lettering
      @big_lettering ||= begin
        printed = (lifts? ? Tally::PRINTED : []) + (@behaviour.any?(:cam) ? DeathCam::PRINTED : []) +
                  (any_episode_can_end? ? EpisodeEnd::PRINTED : [])
        BigLettering.new(build: @b, art: @lettering, printed: printed.uniq, figures: lifts? || any_episode_can_end?,
                         source: @source)
      end
    end

    # THE GUARDS THEMSELVES: where each stands and what state he is in. See GuardPool. Their minds
    # come after the things on the floor, because a guard who falls leaves one.
    def declare_guards
      return unless GuardPool.needed?(@floors)

      @guard_pool = GuardPool.new(build: @b, floors: @floors, tables: @this_floor.tables, behaviour: @behaviour,
                                  lasting: @lasting, view: self)
    end

    def declare_guard_minds
      return if @floors.no_floor_has?(:guards)

      b = @b
      @mind = GuardMind.new(build: b, pool: @guard_pool&.pool, this_floor: @this_floor,
                            door_open: @open, door_linger: @linger,
                            pushwall_cell: ->(slot) { pushwall_cell(slot) },
                            things: @things, dying: @dying, pickups: @pickups,
                            behaviour: @behaviour,
                            sounds: @sounds, rooms: @rooms, view: self,
                            floors: @floors, player: @player, lasting: @lasting, death_cam: @cam,
                            flash: @flash, scoring: @scoring, playthrough: @playthrough, rare_scream_odds: @rare_scream_odds)
    end

    # WHICH ROOMS ARE OPEN TO THE PLAYER'S, which is what stops a guard on the far side of the
    # floor walking a line of sight at you through six walls. It is a fact about the level rather
    # than about guards — see Rooms — and guards are only the first thing to ask it. A cartridge
    # whose floors are one room each, or which has no doors to join rooms with, builds none of it
    # and pays nothing.
    def declare_rooms
      return unless Rooms.needed?(@floors)

      @rooms = Rooms.new(build: @b, floors: @floors, this_floor: @this_floor, door_open: @open,
                         player: @player, lasting: @lasting)
    end

    # WHERE THE WAY OUT OF EACH FLOOR IS, as the first and last cell of its run of exit tiles.
    # Nothing at all on a cartridge holding no floor with one, which is nearly every cartridge:
    # two floors of the whole game have a way out this way, and both are boss floors.
    #
    # Read by the floor's place in the build (FloorTables#declare_per_floor), which a whole build
    # reads from the pack, where it cannot know while building that no floor has one.
    def declare_exit
      return unless any_floor_has_exit?

      tables = @this_floor.tables
      @exit_first = tables.declare_per_floor(:exit_first, width: :half) { |floor| exit_cells_of(floor.level)&.first || 1 }
      @exit_last = tables.declare_per_floor(:exit_last, width: :half) { |floor| exit_cells_of(floor.level)&.last || 0 }
    end

    # ONE FLOOR'S WAY OUT, as the range of cell numbers its exit tiles cover — or nothing where
    # it has none. A floor with no way out is given an EMPTY range (first above last) rather
    # than a cell nobody stands on, so the test costs the same two comparisons everywhere and
    # can never be true by accident.
    #
    # THE CELLS MUST RUN WITHOUT A GAP, because two comparisons is the whole point of doing it
    # this way. Both floors of the game that have a way out lay their tiles side by side in one
    # row, so they do. A floor that did not would silently make a cell between them an exit, so
    # it is refused rather than allowed to be nearly right.
    def exit_cells_of(level)
      cells = level.exits.map { |x, y| (y * level.width) + x }.sort
      return nil if cells.empty?
      unless cells.last - cells.first == cells.length - 1
        raise ArgumentError,
              "the way out of #{level.name.inspect} is #{cells.length} cells that do not lie " \
              "side by side (#{cells.inspect}). Reading it as a range would make the cells " \
              "between them a way out too."
      end

      cells.first..cells.last
    end

    # ONE ARM PER FLOOR, and the arm for the floor being played runs the block, handed that floor
    # and its number. A one-floor cartridge gets one arm with nothing to compare, so it costs what
    # it always did.
    def on_each_floor(&settle)
      @floors.each_with_index do |floor, n|
        if @floors.count == 1 || @playthrough.floor == n
          settle.call(floor, n)
        end
      end
    end

    def shut_every_door
      return if @floors.no_floor_has?(:doors)

      @b.repeat(@this_floor.door_count) do |door|
        @open[door] = 0.0
        @linger[door] = 0
      end
    end

    def put_secret_walls_back
      return if @floors.no_floor_has?(:pushwalls)

      @b.repeat(@this_floor.pushwall_count) do |wall|
        @push_step[wall] = 0
        @push_gone[wall] = 0
        @push_wait[wall] = 0
      end
    end

    # Where a wall code's lit picture sits in the row of pictures, counting from one so that
    # zero can mean open floor.
    def wall_picture(code)
      at = @atlas.position_of(@atlas.texture_index(code, WallAtlas::LIT))
      at && at + 1
    end

    def door_pictures(floor)
      floor.doors.doors.map { |door| @atlas.position_of(floor.doors.picture_for(door)) }
    end

    # A push wall is made of an ordinary wall, so it wears that wall's picture and picks
    # between its lit and dark form the way any wall does.
    def push_pictures(floor)
      floor.pushwalls.codes.map { |code| wall_picture(code) - 1 }
    end

    # A number as a table will really hold it, to the places a variable with a fraction keeps.
    def round_as_table(number)
      places = VBlank::DSL::Fraction::DEFAULT_BITS
      VBlank::DSL::Fraction.scale(number, places) / (1 << places).to_f
    end

    # Plane 1 says which way the player starts; the angle table runs clockwise from east.
    def facing_angle(facing)
      { east: 0, south: QUARTER, west: QUARTER * 2, north: QUARTER * 3 }.fetch(facing)
    end

    def walk
      b = @b
      @mind&.update_men_nearby
      if b.held(:a)
        @player.angle -= TURN_UNITS_RUNNING if b.held(:left)
        @player.angle += TURN_UNITS_RUNNING if b.held(:right)
      else
        @player.angle -= TURN_UNITS_WALKING if b.held(:left)
        @player.angle += TURN_UNITS_WALKING if b.held(:right)
      end

      @stepx = @sin[@player.angle + QUARTER] * WALK
      @stepy = @sin[@player.angle] * WALK
      @stepx = -@stepx if b.held(:down)
      @stepy = -@stepy if b.held(:down)

      if b.held(:up) || b.held(:down)
        take_step
        take_step if b.held(:a)
      end
      step_sideways
      note_running

      @pickups.update
      reached_exit
      move_doors
      move_walls
    end

    # THE STEP ITSELF, wherever it came from. Each direction is tried on its own, so a player
    # pressed against a wall slides along it instead of stopping dead — one of the two moves
    # still lands. A sideways step goes through exactly this, or strafing into a wall would put
    # you through it.
    def take_step
      @nx = @player.x
      @nx += @stepx
      if free?(@nx.to_i, @player.y.to_i)
        if man_in_step?(@nx, @player.y)
          @sounds.play_hit_wall
        else
          @player.x = @nx
        end
      else
        @sounds.play_hit_wall
      end

      @ny = @player.y
      @ny += @stepy
      if free?(@player.x.to_i, @ny.to_i)
        if man_in_step?(@player.x, @ny)
          @sounds.play_hit_wall
        else
          @player.y = @ny
        end
      else
        @sounds.play_hit_wall
      end
    end

    # A floor with nobody on it has nobody to walk into.
    def man_in_step?(x, y) = @mind ? @mind.man_in_step?(x, y) : false

    # STEPPING SIDEWAYS, which the shoulder buttons do.
    #
    # The original had this on a MODIFIER — hold Alt and left/right sidestep instead of turning
    # (wl_agent.cpp, ControlMovement) — so in 1992 you could not turn and strafe at once. On a
    # pad they can be their own two buttons, and then you can: hold R and hold left and you
    # orbit what you are shooting at, which is the whole of how a boss fight is fought. He has
    # eight hundred and fifty hit points, no flinch, and a six-shot burst; turning alone leaves
    # you nothing to do but back away in a straight line.
    #
    # A QUARTER TURN EITHER SIDE OF WHERE YOU ARE LOOKING, at the same speed you walk — which is
    # the original's own arrangement: it thrusts at `angle ± ANGLES/4` with the same BASEMOVE the
    # forward step uses.
    #
    # WHERE THE TWO VECTORS COME FROM. The forward step is (cos, sin) of where you are looking,
    # which is what the two table reads above it are. A quarter turn off that is (-sin, cos) one
    # way and (sin, -cos) the other — the SAME PAIR OF READS with the roles swapped, and then one
    # of the two flipped. So a sidestep costs a sign, not a second angle.
    #
    # Reading it against facing east, where sin is 0 and cos is 1: the pair is (0, 1), which is
    # south, because the angle table runs clockwise and y counts down the screen. Flipping y
    # gives north, which is your left hand. Flipping x leaves south, which is your right.
    def step_sideways
      b = @b
      if b.held(:l) || b.held(:r)
        @stepx = @sin[@player.angle] * WALK
        @stepy = @sin[@player.angle + QUARTER] * WALK
        @stepy = -@stepy if b.held(:l)
        @stepx = -@stepx if b.held(:r)
        take_step
        take_step if b.held(:a)
      end
    end

    # RUNNING IS HOLDING A, which is twice the walk (RUNMOVE against BASEMOVE) as two steps, so each
    # has its own collision test and a run cannot jump a wall. The pad has no button to spare, and A
    # is read on its edge to use a door, so the same thumb presses a door and runs at it.
    #
    # WHAT A GUARD'S AIM ASKS is whether the thrust of this move reached RUNSPEED (T_Shoot). A run
    # does. A walk alone does not, and Thrust adds up, so a walk with a sidestep does as well.
    def note_running
      b = @b
      forward = b.held(:up) || b.held(:down)
      sideways = b.held(:l) || b.held(:r)
      @player.running = 0
      @player.running = 1 if forward && sideways
      @player.running = 1 if b.held(:a) && (forward || sideways)
    end

    # HAVE YOU WALKED OUT OF THE EPISODE? See Level::EXIT for why this and not the boss's death
    # is what ends one.
    #
    # TWO COMPARISONS, because a floor's exit cells lie side by side and so their cell numbers
    # run without a gap — checked while the cartridge is built rather than assumed (see
    # #exit_cells_of). A floor with no way out carries a range nothing can be inside.
    def reached_exit
      return unless @exit_first

      @here = (@player.y.to_i * @this_floor.width) + @player.x.to_i
      leave_by_exit if @here >= @exit_first[@playthrough.floor] && @here <= @exit_last[@playthrough.floor]
    end

    # ...AND THE CEREMONY, on a copy of the game that holds his pictures.
    def leave_by_exit
      return @victory.won unless @march

      @march.begin_march
    end

    # Can the player stand here? Open floor, or a doorway whose panel has slid far enough out
    # of the way to fit through.
    #
    # Written as nested tests rather than one joined condition on purpose: joining them with
    # "and" would work out BOTH sides, and the second one reaches into the list of doors by a
    # number that is only a door number when the first side is true.
    def free?(x, y)
      @spot = (y * @this_floor.width) + x
      @foot = @this_floor.cell(@spot)
      @can = 0
      @can = 1 if @foot == 0
      # A lever is a wall and stays one however hard you walk at it, so everything below is
      # skipped for one — and skipped rather than added to, so a lever's number can never be read
      # as a door's or a push wall's. Only on a floor that has a lift; see the walk.
      if lifts?
        mark_foot_walkable if @this_floor.no_lever?(@foot)
      else
        mark_foot_walkable
      end
      # ...and a barrel in the way stops you on open floor, which nothing else here does.
      @this_floor.when_blocked(@spot) { @can = 0 }
      @can == 1
    end

    # WHERE PUSH WALL +slot+ OF THIS FLOOR STANDS NOW, as a flat cell number of the floor: where it
    # started, moved on by however many cells it has gone.
    def pushwall_cell(slot) = @push_home[@this_floor.pushwall(slot)] + (@push_gone[slot] * @push_step[slot])

    # A doorway you can fit through, or a cell a push wall has left. Everything else under a foot
    # is either plain floor, which is settled above, or something solid, which needs no test.
    def mark_foot_walkable
      @this_floor.dispatch_cell(@foot, pushwall: lambda {
        # A cell a push wall could reach is floor unless the wall is standing in it now.
        @slot = @this_floor.pushwall_in(@foot)
        @pcell = pushwall_cell(@slot)
        @can = 1 if @pcell != @spot
      }, door: lambda {
        @slot = @this_floor.door_in(@foot)
        @can = 1 if @open[@slot] > DOOR_WALKABLE
      })
    end

    # Press the button facing a door and it opens. The reach is short on purpose: you have to
    # be at the door, not merely pointing at it from across the room.
    #
    # A PRESS, so this is on the pass with the trigger rather than on the clock with the walk:
    # the button is read on its edge, and a routine run again for each frame a late pass
    # answered for would read the same press two or three times.
    def open_door
      b = @b
      if b.pressed(:a)
        @nx = @player.x
        @nx += @sin[@player.angle + QUARTER] * DOOR_REACH
        @ny = @player.y
        @ny += @sin[@player.angle] * DOOR_REACH
        @ahead = (@ny.to_i * @this_floor.width) + @nx.to_i
        @foot = @this_floor.cell(@ahead)

        if lifts?
          if @this_floor.lever?(@foot)
            pull_lever
          else
            use_door_or_pushwall
          end
        else
          use_door_or_pushwall
        end
      end
    end

    # The button meeting a wall that slides away, or a door.
    def use_door_or_pushwall
      @this_floor.dispatch_cell(@foot, pushwall: -> { shove_wall }, door: lambda {
        @slot = @this_floor.door_in(@foot)
        # A locked door wants its key. Without it, nothing happens at all.
        #
        # Nested rather than joined with "or", because joining works out BOTH sides — and the
        # second side divides by which key is wanted, which is nought for a door that wants none.
        @want = @door_lock[@this_floor.door(@slot)]
        @can = 0
        @can = 1 if @want == 0
        @can = 1 if @want > 0 && (@player.keys / @want) % 2 == 1
        if @can == 1
          # ...and it is heard only when it was SHUT. Pressing at a door already open tops its
          # count back up, which is not a door opening and does not sound like one.
          @sounds.door_opens if @open[@slot] == 0.0
          @linger[@slot] = DOOR_LINGER
        else
          @sounds.play_adlib_named(:no_way)
        end
      })
    end

    # PULL THE LEVER AND THE FLOOR IS OVER.
    #
    # It does not end on this frame, and the wait is not padding: the lever swaps to its pulled
    # picture and the player gets to see it do that before the screen changes. A lift that ended
    # the floor on the same frame you pulled it would never show the second picture at all. The
    # original waits here too, and for a reason worth keeping — it plays the lift's sound and
    # then waits for the sound to finish before showing the tally.
    #
    # SO THE WAIT IS THE SOUND, and that is where the number comes from rather than from taste:
    # the recording is two thirds of a second, which is forty frames. See LIFT_WAIT.
    #
    # ONLY FACING EAST OR WEST. The original decides which cell you are using by snapping your
    # angle to a cardinal direction, and it allows a lever on two of the four — a lever you are
    # facing north or south at does nothing at all. It reads as a quirk and it is load-bearing:
    # it is the reason id could ship a blank picture for the lever's other face. Here the test is
    # the same one written the way this renderer thinks, which is that the east-west part of
    # where you are looking is the bigger part.
    #
    # A LEVER ALREADY PULLED IGNORES YOU, so leaning on the button does not restart the count.
    def pull_lever
      @across = @sin[@player.angle + QUARTER].abs
      @along = @sin[@player.angle].abs
      if @across > @along && @pulled < 0
        @pulled = @ahead
        @lift_wait = lift_wait_frames
        @lift_wait = LIFT_WAIT if @lift_wait == 0
        # WHERE THE LIFT GOES is decided by the cell the player is standing on, not by the lever
        # — which is the original's own test, and is why nothing here has to model a car. A floor
        # has one such cell or none, so this is a comparison against a number settled at build
        # time rather than a table to look in.
        # One comparison, whatever the cartridge holds: which cell means the secret lift on THIS
        # floor was settled when the floor started (see #select_floor), so there is no arm
        # per floor here and no table to read.
        unless @floors.no_floor_has?(:secret_cars)
          @here = (@player.y.to_i * @this_floor.width) + @player.x.to_i
          @lift_secret = 1 if @here == @this_floor.secret_car
        end
        @sounds.level_done
      end
    end

    # The floor ends when that count runs out, with the screen that adds it up. Pressing on from
    # there is what takes you down, and the playthrough decides where to.
    def run_lift
      if @lift_wait > 0
        @lift_wait -= 1
        @tally.floor_finished if @lift_wait == 0
      end
    end

    # Lean on a secret wall and it goes. Which way it goes is which way you are pushing, taken
    # to the nearer of the two axes — you cannot shove a wall diagonally.
    def shove_wall
      @slot = @this_floor.pushwall_in(@foot)
      # Only from its own cell, and only once. A wall already on the move ignores you.
      if @ahead == @push_home[@this_floor.pushwall(@slot)] && @push_step[@slot] == 0
        @across = @sin[@player.angle + QUARTER].abs
        @along = @sin[@player.angle].abs
        if @across > @along
          if @sin[@player.angle + QUARTER] > 0.0
            @push_step[@slot] = 1
          else
            @push_step[@slot] = -1
          end
        elsif @sin[@player.angle] > 0.0
          @push_step[@slot] = @this_floor.width
        else
          @push_step[@slot] = -@this_floor.width
        end
        @push_wait[@slot] = Pushwalls::FRAMES_PER_CELL
        # Found, and counted once: this arm only runs for a wall standing in its own cell that
        # is not already moving, so leaning on the same wall again cannot count it twice.
        @player.secrets += 1
        @sounds.secret_wall
      end
    end

    # Every push wall, every frame. One that has been shoved counts down to its next cell and
    # stops after two — which is what makes a secret passage a passage rather than a hole.
    def move_walls
      return if @floors.no_floor_has?(:pushwalls)

      @b.repeat(@this_floor.pushwall_count) do |wall|
        @wait = @push_wait[wall]
        if @wait > 0
          @push_wait[wall] = @wait - 1
          if @wait == 1
            @gone = @push_gone[wall] + 1
            @push_gone[wall] = @gone
            @push_wait[wall] = Pushwalls::FRAMES_PER_CELL if @gone < Pushwalls::DISTANCE
          end
        end
      end
    end

    # Every door, every frame. A door with time left on it is going open; one without is going
    # shut. That one number is the whole of a door's mind, and it is what makes "open, wait,
    # then close" a subtraction rather than a state machine.
    #
    # Standing in the doorway tops the count back up, so a door cannot shut on you.
    def move_doors
      return if @floors.no_floor_has?(:doors)

      @b.call :move_doors
    end

    # A ROUTINE OF ITS OWN, because the frame's step is too big for the quick memory and this is nine
    # tenths of its time, on a floor with a good many doors.
    #
    # A SHUT DOOR WITH NO TIME ON IT IS LEFT ALONE, which is nearly all of them nearly always. It pays
    # the two reads and the two tests and none of the sliding.
    def declare_door_movement
      @b.func(:move_doors) do
        @here = @this_floor.cell_at(@player.x.to_i, @player.y.to_i)
        @b.repeat(@this_floor.door_count) do |door|
          @linger[door] = DOOR_LINGER if @here == @this_floor.cell_of_door(door)
          @wait = @linger[door]
          @swing = @open[door]
          if @wait > 0
            @linger[door] = @wait - 1
            # The last frame of standing open: after this one it starts to swing shut, which is
            # the moment to hear it. Tested here rather than on the way down so it sounds once.
            # A man in the doorway keeps it at this last frame, and it asks again on the next pass,
            # as CloseDoor is asked again every tic until it can shut (wl_act1.cpp, DoorOpen).
            if @wait == 1
              if @mind
                if @mind.man_in_doorway?(@this_floor.cell_of_door(door))
                  @linger[door] = 1
                else
                  @sounds.door_shuts
                end
              else
                @sounds.door_shuts
              end
            end
            @swing += (DOOR_WIDE - @swing).clamp(-DOOR_STEP, DOOR_STEP)
            store_door_swing(door)
          elsif @swing > 0.0
            @swing += (0.0 - @swing).clamp(-DOOR_STEP, DOOR_STEP)
            store_door_swing(door)
          end
        end
      end
    end

    # A DOOR THAT MOVED CHANGES WHICH ROOMS ARE OPEN, and this is where that is cheapest to notice: the
    # old openness is still in hand and the new one is beside it, so it is one comparison. Asked
    # anywhere else it would mean walking the doors again.
    def store_door_swing(door)
      @rooms.mark_door_moved if @swing != @open[door] if @rooms
      @open[door] = @swing
    end

    # One strip: walk a ray out to the wall it meets, then stretch a column of that wall's
    # picture to the height its distance earns.
    #
    # THE WALK GOES FROM GRID LINE TO GRID LINE, and that is the whole idea. A wall stands ON
    # a grid line, so stepping to the next line lands exactly on the surface — which gives
    # the true distance and the true place along the face. Walking in steps of a fixed size
    # instead stops somewhere INSIDE the wall, and has to make do with both: the distance
    # comes out in lumps, and dividing by it turns a lump into a jump of several pixels, so a
    # flat wall arrives as a staircase and its bricks slide about. It is also fewer steps —
    # about two a cell crossed, against eight.
    def cast(col)
      b = @b
      width = @this_floor.width

      # Which way the ray points, and how far along it from one grid line to the next — one
      # answer for the lines running one way, one for the lines running the other. The angle was
      # left pointing here by the ray before this one; see #place_eye. With the original's
      # projection, each strip's angle is read from its table instead.
      @ang = @player.angle + @strip_turn[col] if @projected
      @dx = @sin[@ang + QUARTER]
      @dy = @sin[@ang]
      @deltax = @reach[@ang + QUARTER]
      @deltay = @reach[@ang]

      # WHERE THE RAY HAS GOT TO, AS ONE CELL NUMBER, and that is worth more than it looks. Which
      # cell of the map a column and a row name is a multiply and two adds, on every step of every
      # ray. Moving a row is adding the width of the floor, so the number can simply be kept.
      @walked = @eye_cell
      # Nothing else is cleared here. The walk always takes at least one step, and every step
      # says which side of a cell it crossed, so `side` is written before anything reads it — and
      # `wall` is read only to work out a picture for a strip that a ray which met nothing does
      # not draw.
      @hit = 0

      # How far to the FIRST line of each kind, which depends on which way the ray leans:
      # leaning back it is what has already been crossed of this cell, leaning forward it is
      # what is left of it. Both distances belong to the player rather than to this ray.
      if @dx < 0
        @stepmx = -1
        @sidex = @fracx * @deltax
      else
        @stepmx = 1
        @sidex = @backx * @deltax
      end
      if @dy < 0
        @stepmy = -width
        @sidey = @fracy * @deltay
      else
        @stepmy = width
        @sidey = @backy * @deltay
      end

      # Take whichever line is nearer, every time. That is all there is to it — and it stops
      # the moment it meets a wall, which is well before the last crossing it is allowed: over
      # the first floor a ray crosses four and a bit grid lines, so the ceiling is generous and
      # costs nothing.
      #
      # `side` is also which of a wall's two pictures the face wears, as an offset from its first.
      # A step in x crosses a line running north and south, and the original draws that face with
      # the second, darker picture, vertwall; a step in y crosses one running east and west, drawn
      # with the first, horizwall (wolf4sdl: wl_draw.cpp, HitVertWall and HitHorizWall; wl_main.cpp,
      # SetupWalls).
      b.repeat(CROSSINGS, stop_when: @hit == 1) do
        if @sidex < @sidey
          @sidex += @deltax
          @walked += @stepmx
          @side = WallAtlas::DARK
        else
          @sidey += @deltay
          @walked += @stepmy
          @side = WallAtlas::LIT
        end
        @cell = @this_floor.cell(@walked)
        if @cell > 0
          # Something is here. Only now is it worth asking WHICH kind, because the ray has
          # stopped either way — every step before this one paid a single test and no more.
          #
          # A floor with no lift on it never asks about one: the map cannot hold a lever there,
          # so the test would be a comparison that is false for ever. The boss floor is exactly
          # that floor — you finish it by killing the boss.
          if lifts?
            if @this_floor.lever?(@cell)
              meet_lever
            else
              meet_cell(width)
            end
          else
            meet_cell(width)
          end
        end
      end

      # The crossing that landed on the wall counted a whole line's worth too far — take that
      # back and what is left reaches the surface itself. A door has already worked out its own
      # distance, because its panel does not stand on a grid line.
      if @isdoor == 0
        if @side == WallAtlas::DARK # a step in x
          @dist = @sidex - @deltax
        else
          @dist = @sidey - @deltay
        end
      end

      # Correct for the fan: a ray angled away from centre travels further to reach the same
      # flat wall, and without this a straight wall bows outward at the edges of the view.
      if @projected
        @depth = @dist * @sin[@strip_turn[col] + QUARTER]
      else
        @depth = @dist * @sin[(col * SPREAD) + QUARTER - ((@layout.strips - 1) * SPREAD / 2)]
      end

      # ...AND NO NEARER THAN THIS, which is not about perspective. See NEAREST.
      @depth = @depth.clamp(NEAREST, FAR)

      # The perspective divide, which is the whole trick: a wall twice as far away covers half
      # as much of the screen.
      #
      # NOTHING IS ADDED TO THE DISTANCE AND NOTHING CAPS THE HEIGHT. Both used to be here,
      # and both were lies about perspective that showed at exactly the moment the player
      # could see them best: adding to the distance holds a near wall short, by nearly half at
      # half a cell away, and capping the height stops the wall growing at all in the last
      # stretch before you touch it. They were there because a tall column used to cost every
      # row it had, on screen or not. It costs what shows now, so the height can be what
      # perspective actually says — and a wall you are nose-to-nose with fills the screen with
      # a few enormous bricks, which is right.
      # Rounded to the nearest whole pixel rather than always down. A wall square-on stands at
      # ONE height, and dropping the fraction puts every strip whose height lands exactly on a
      # whole number at the mercy of the last bit — half of them fall to the pixel below and
      # the top edge of a flat wall wanders.
      @colh = (@wall_scale / @depth + 0.5).to_i
      @top = @layout.view_y + @layout.horizon
      @top -= @colh / 2

      draw_strip(col)

      # ...and leave the angle pointing at the next strip along.
      @ang += SPREAD unless @projected
    end

    # Does this floor have a lift at all? Every lever test is built only when it does — see the
    # note in the walk.
    # Does ANY floor have a lift? The lever code is emitted for the cartridge rather than for one
    # floor, so a game whose second floor has a lift emits it even while the first is being
    # played. A game with none anywhere emits none.
    def lifts? = !@floors.no_floor_has?(:lifts)

    # The two things in a cell that are more than a wall, and the wall that is only a wall.
    def meet_cell(width)
      @this_floor.dispatch_cell(@cell, pushwall: -> { meet_pushwall(width) }, door: -> { meet_door }, wall: lambda {
        @hit = 1
        @wall = @cell - 1 + @side
        @isdoor = 0
      })
    end

    # A RAY MEETS A LEVER, which is a wall that wears one of two pictures.
    #
    # The map cannot say which, for the same reason it cannot say where a push wall is: it lives
    # in the cartridge and cannot be written to. So the map says only "a lever", and which single
    # cell has been pulled is one number in memory.
    #
    # ONE CELL, not the whole lift, which is what the original does — it flips the tile you used
    # and no other. That matters more than it sounds: a car has a lever on two or three of its
    # walls, and flipping them all would show the pulled picture on faces the original never
    # shows it on. See the note on pulled_picture for why those faces are worth avoiding.
    def meet_lever
      @hit = 1
      @isdoor = 0
      if @pulled == @walked
        @wall = pulled_picture + @side
      else
        @wall = lever_picture + @side
      end
    end

    # Where the two lever pictures sit in the row of them, worked out while building. A lever
    # does not turn, so which of a picture's two faces shows is the only choice left to the walk.
    def lever_picture = @atlas.position_of(@atlas.texture_index(Elevator::SWITCH, WallAtlas::LIT))

    # THE PULLED LEVER HAS ONLY ONE REAL FACE, and finding that out was the thing that explained
    # the whole shape of this feature.
    #
    # Of the 106 wall pictures in the game, exactly one is a single flat colour: the LIT face of
    # the pulled lever. That looks like a decoding fault until you read what the original does
    # with the lever — you may only pull one while facing EAST or WEST, so the only face of a
    # pulled lever a player can ever be looking at is a vertical one, which is the dark face. id
    # shipped a blank for the face nobody can reach. Reproducing the facing rule is therefore not
    # pedantry about a quirk; it is what keeps the blank off the screen.
    def pulled_picture = @atlas.position_of(@atlas.texture_index(Elevator::PULLED, WallAtlas::LIT))

    # A RAY REACHES A CELL A PUSH WALL COULD BE IN, which is not the same as one it IS in.
    #
    # The map cannot say where a push wall is, because the map is in the cartridge and a push
    # wall moves. So the map marks everywhere one could ever get to, and the answer is worked
    # out here: where it started, plus how far it has gone in the direction it was shoved. If
    # that is this cell it is a wall like any other; if not, this cell is the floor the map
    # always said it was and the ray carries straight on.
    def meet_pushwall(width)
      @push = @this_floor.pushwall_in(@cell)
      @pcell = @push_home[@this_floor.pushwall(@push)]
      @pcell += @push_gone[@push] * @push_step[@push]
      if @pcell == @walked
        @hit = 1
        @isdoor = 0
        @wall = @push_face[@this_floor.pushwall(@push)] + @side
      end
    end

    # A RAY MEETS A DOORWAY, which is not the same as meeting a wall.
    #
    # The panel stands across the MIDDLE of the cell, so the ray does not stop where it came
    # in: it carries on half a cell further and asks what is there. Three things can happen.
    # It can leave the cell sideways before it ever reaches the middle, and then the doorway
    # was just a gap it passed beside. It can reach the middle where the panel has slid away,
    # and pass through. Or it can reach the middle where the panel still is, and stop.
    #
    # The half-cell step is the same for either kind of panel, because the distance from one
    # grid line to the next along this ray is exactly what the walk already keeps.
    def meet_door
      @door = @this_floor.door_in(@cell)

      if @door_across[@this_floor.door(@door)] == 0
        @mid = @sidex - (@deltax / 2)         # half a cell back from the far side
        @wallx = @player.y + (@mid * @dy)           # ...and where the ray is by then
        @edge = @wallx.to_i - (@walked / @this_floor.width)
      else
        @mid = @sidey - (@deltay / 2)
        @wallx = @player.x + (@mid * @dx)
        @edge = @wallx.to_i - (@walked % @this_floor.width)
      end

      # Still inside this cell when it got there? If not the ray went by the doorway rather
      # than into it, and the walk carries on as if nothing were here.
      if @edge == 0
        # The panel has slid this far out of the way, so the ray passes through anything up to
        # there and meets the panel beyond it.
        @slid = @open[@door]
        @wallx -= @wallx.to_i.to_f # how far across the cell, with the whole cells taken off
        if @wallx > @slid
          @hit = 1
          @isdoor = 1
          @dist = @mid
          @wall = @door_picture[@this_floor.door(@door)]
          @wallx -= @slid
        end
      end
    end

    # WHICH WAY THE FACE TURNS decides two things, and the walk has already answered it: a ray
    # that stepped across a line running one way met a face running that way, and where along
    # that face it landed is the OTHER coordinate of the point it stopped at.
    #
    # Each wall keeps two pictures side by side, the lit one then the darker one, so the same
    # answer picks between them for nothing — which is where the whole game gets its sense of
    # light.
    def draw_strip(col)
      # A door has already said where along its panel the ray landed, and which picture it
      # wears — its panel does not turn, so there is nothing to pick.
      if @isdoor == 1
        strip(col, (@wall * TEX) + texture_column)
      else
        if @side == WallAtlas::DARK # a face running north and south, so along it is y
          @wallx = @player.y + (@dist * @dy)
        else
          @wallx = @player.x + (@dist * @dx)
        end
        strip(col, (@wall * TEX) + texture_column)
      end
    end

    # Where along the face the ray landed, as one of the picture's columns: the part of the
    # crossing point that is past the grid line the wall stands on.
    def texture_column = (@wallx * TEX).to_i % TEX

    # The whole strip is one walk down the screen. Its pixels all show the same column of the
    # same picture at the same height, so asking for them one at a time worked the same answer
    # out three times over.
    #
    # The height is also left behind for whatever stands in the room, which reads it to know
    # what it is behind. A ray that met nothing leaves nothing, so a guard at the end of an
    # open corridor is not held back by a wall that is not there.
    #
    # WHAT THE WALLS COST. The pixels this draws are most of the walls routine (about two thirds
    # of it) and the biggest single thing in a frame walking about a floor; the walk that finds
    # them (#cast) is small beside them. Read off the console, a row of a strip on screen is
    # eight instructions for its four pixels: one byte of the picture read from the cartridge,
    # doubled into a halfword, two halfword stores, the step down the picture, the step down the
    # screen, the count and the branch. VBlank sets the cartridge to its fastest reads at
    # power-on. The loop is VBlank's draw_column_at; the game decides only how many pixels it
    # asks for.
    #
    # Read with dump_func, the listing prints the second store as `[r11]` where the word in the
    # cartridge says `[r11, #2]`, and the byte read as LDR. The bytes are right and so is the
    # picture: every strip is one colour across its four pixels on the console.
    def strip(col, slice)
      b = @b
      depth = @standing&.depth
      if @hit == 1
        depth[col] = @colh if depth
        b.draw_column_at :walls, slice: slice, x: @layout.view_across(col * COLUMN_W), top: @top, height: @colh,
                                 width: COLUMN_W
      elsif depth
        depth[col] = 0
      end
    end
  end
end
