# frozen_string_literal: true

module Wolf3D
  # EVERYTHING THAT STANDS IN THE LEVEL, and how it gets on the screen: the guards, and the
  # lamps and barrels and bones they stand among.
  #
  # None of it is a wall, and all of it is drawn the same way. A thing standing in the world is
  # a flat picture always turned to face you — a billboard — and putting one on the screen is
  # two numbers: how far in front of the eye it is, which decides its size, and how far to the
  # side of the line you are looking down, which decides where it lands across the screen. Then
  # it is drawn as strips of a stretched picture exactly as a wall is.
  #
  # WHY IT IS NOT A HARDWARE SPRITE, which the console would draw for free: the console composes
  # sprites over the picture and knows nothing about what the picture means, so a guard standing
  # behind a pillar would be drawn in front of it. Depth is the whole problem here, and only the
  # thing that drew the walls knows how far away each strip of them ended up.
  #
  # WHAT LIVES HERE AND WHAT DOES NOT: this puts things on the screen. Where a guard is going
  # and what he is thinking about is the mind's business, and the view's own business is walls.
  class Billboards
    # WORKING ROOM, every name below: one frame's, and given its first number in
    # #declare_scratch in the same groups.
    #
    # Where a thing stands from the eye (#place, #size_on_screen): its offset from the player,
    # how far in front and to the side that comes to, and the size one over that distance gives.
    # wolf4sdl: wl_draw.cpp, TransformActor's gx/gy, nx/ny and scale.
    game_variables :rx, :ry, :fwd, :sideways, :scale, saved: false
    # What one thing comes to on screen, which the queue keeps (#size_on_screen, #pick_pose):
    # its picture, which of eight ways round it shows, where it lands across, how tall it stands
    # and its top row. wolf4sdl: wl_draw.cpp, visobj_t's shapenum, viewx and viewheight.
    game_variables :shape, :pose, :cx, :theight, :ttop, saved: false
    # The strips of the screen its square covers, and whether any of them is in front of the walls
    # (#covers_any_strips, #in_front_of_walls). +shows+ outlives the frame's drawing: a guard
    # reads it to know he was seen.
    game_variables :lstrip, :s0, :s1, :shows, saved: false
    # The queue, furthest first (#add_to_queue, #draw_queue): how many are in it, and
    # the slot being moved along.
    game_variables :at, seen: :billboards_seen, saved: false
    # Drawing one thing (#read_shape, #band_visible, #draw_strips, #draw_strip):
    # the picture's first and last columns and rows that hold anything, the rows of the screen
    # those come to, and the walk across the picture strip by strip.
    game_variables :pfirst, :plast, :ptop, :pbottom, :band_top, :band_bottom, :tex, :tstep, :tstrip, :tcol,
                   saved: false

    # HOW FAR FORWARD A STANDING THING IS NUDGED before its distance is used. A guard stands in
    # the middle of his cell, so half of him is in the cell behind — which can be a wall, and
    # then the wall would be drawn over his front. Moving him a quarter of a cell toward the eye
    # settles it, and it is what the original does.
    NUDGE = 0.25

    # ...and scenery is nudged half as far, which is also the original's number. A lamp is a
    # thinner thing than a man, and it stands where it was put rather than walking up to a wall.
    SCENERY_NUDGE = 0.125

    # How near a thing can get before it is not drawn at all. The height is one over the
    # distance, so a thing at arm's length is thousands of pixels tall and one at nothing at all
    # does not fit in a number.
    NEAREST = 0.34

    # HOW MANY STANDING THINGS ONE FRAME CAN DRAW. Everything that will actually show goes on the
    # queue, and the queue has to end somewhere. The original keeps fifty and stops adding there.
    #
    # IT IS PAID FOR IN THE CONSOLE'S QUICK MEMORY, which is the same 32K the framework keeps the
    # game loop in — so every slot here is a slot the loop does not get, and a queue long enough
    # to be comfortable is a queue that pushes the whole frame out to the cartridge and costs two
    # and a half times more than it saves.
    #
    # SO THE NUMBER IS MEASURED RATHER THAN CHOSEN. Standing in open cells of all sixty floors of
    # the real game in turn and looking sixteen ways from each: at most 42 things could be seen
    # at once anywhere in the game. This is half again as many.
    MOST_AT_ONCE = 64

    # HOW FAR AWAY EACH STRIP OF THE SCREEN ENDED UP, kept as the HEIGHT the wall was drawn at
    # rather than as a distance. The two say the same thing — a wall twice as far away is half
    # as tall — but the height is the number the drawing already worked out, so a guard is put
    # behind a wall by comparing two numbers that both exist rather than by working out a second
    # distance. Taller means nearer, and a strip where the ray met nothing holds nought.
    #
    # IT IS ABOUT WALLS AND ONLY WALLS. A wall fills its strip from the ceiling to the floor, so
    # anything further off in that strip is behind all of it and nothing of that thing shows —
    # one number an answer. A standing thing is a picture with holes in it and settles nothing of
    # the kind, which is why the things sort themselves out among each other instead.
    attr_reader :depth

    # +player+ is where the eye is and which way it points.
    # +floors+ is every floor the cartridge holds, when there is more than one, and +this_floor+
    # says where the floor being played begins in the tables of every floor's pieces and how many
    # it has. +pictures+ says where the row of things' pictures comes from (ViewPictures).
    def initialize(build:, things:, player:, scenery: nil, pool: nil, mind: nil, march: nil,
                   pickups: nil, floors: nil, this_floor: nil,
                   rooms: nil, piece_room: nil, pictures: ViewPictures::Baked.new(build))
      @b = build
      @screen = ScreenLayout.of(build) # Where the view is, which everything here stands in
      @wall_scale = FirstPerson.wall_scale(@screen)
      @things = things
      @pictures = pictures
      @player = player
      @scenery = scenery
      @floors = floors
      @this_floor = this_floor
      @rooms = rooms          # which rooms are open to the player's, or nil where nothing shuts off
      @piece_room = piece_room # ...and which room each piece stands in, settled while building
      @pool = pool
      @mind = mind
      @pickups = pickups  # what is still lying on the floor, and where a guard dropped one
      @march = march      # BJ running out of the castle, or nil
      @thrown = mind&.thrown # what is in the air, or nil on a cartridge where nobody throws
      @banner = @things.position_of(Enemy::DEATH_CAM_PICTURE) || 0
      declare
    end

    # EVERYTHING STANDING IN THE LEVEL, after the walls it has to stand behind. Look at all of
    # it first and draw it afterwards, FURTHEST FIRST — so a nearer thing paints over a further
    # one, and where the nearer one is see-through the further one is simply left showing.
    #
    # That order is the whole of putting one standing thing in front of another, and it is the
    # original's own answer. Nothing else works: a thing cannot claim the strips it covers the
    # way a wall does, because a lamp is its picture at the top of its square and its light at
    # the bottom with a hole between, and a guard standing in that hole is looked at THROUGH it.
    def draw
      @seen = 0
      look_at_scenery
      # Which way the eye is pointing was worked out once for the frame already, before the
      # guards thought — the shot needed it too.
      @pool&.each { |guard| look_at_guard(guard) }
      @thrown&.pool&.each { |shot| look_at_something_thrown(shot) }
      look_at_bj if @march
      @b.call :draw_queue
    end

    # THE WORDS DEATH CAM, a thing as tall as the view standing in the middle of it, over everything
    # and in the place of the gun (DrawPlayerWeapon, wl_draw.cpp).
    def draw_death_cam_banner
      @theight = @screen.view_h + 1
      @cx = @screen.view_w / 2
      @ttop = @screen.view_y
      @shape = @banner
      @b.call :draw_standing_thing
    end

    private

    FP = FirstPerson

    # The screen's row the eye line is on, which a standing thing is centred on.
    def eye_row = @screen.view_y + @screen.horizon

    def declare
      b = @b
      declare_scratch
      @pictures.declare_things(@things)

      @depth = b.list :_seen_at, capacity: @screen.strips
      @screen.strips.times { @depth << 0 }

      # WHAT IS ON SCREEN THIS FRAME, and it is a queue rather than a record of the screen: the
      # picture each thing wears, where it lands across the screen, and how tall it stands. Kept
      # furthest first, which is the order they are drawn in. Working room, like the depths above:
      # each frame writes it afresh, so a saved game never holds it.
      @seen_shape = slots(:_seen_shape)
      @seen_across = slots(:_seen_across)
      @seen_height = slots(:_seen_height)

      # WHICH COLUMNS OF EACH PICTURE hold anything, read by where the picture sits in the row
      # rather than by what is wearing it — a shooting guard is a different shape from a walking
      # one, a lamp is thinner than either, and all three are asked the same question.
      edges = @pictures.declare_thing_edges(@things)
      @first_column = edges.first_column
      @last_column = edges.last_column
      @first_row = edges.first_row
      @last_row = edges.last_row

      declare_scenery
      declare_guard_drops
      declare_guards

      # DRAWING ONE OF THEM IS A ROUTINE, and it has to be. It is by far the biggest piece of
      # code here, and a guard and a lamp want every word of it — so written straight it lands
      # in the frame twice over. That is not just waste: the framework keeps the code a frame
      # spends its time in inside the console's quick memory, there is 32K of it, and a second
      # copy of this was enough to push the whole game loop out. Everything then runs from the
      # cartridge instead, which costs about two and a half times as much — a frame that was
      # slow becomes a frame that crawls, and none of it shows up as the scenery's fault.
      # IT CARRIES ITS OWN EDGES, and that is not belt and braces. The view wraps its drawing in
      # the rows it owns so that a thing too tall for them is cut off rather than painted over
      # the status bar — but a routine's body is built where it is DECLARED, not where it is
      # called, and this one is declared out here. So the view's edges never reached it: walk
      # into a thing standing on the floor and it is drawn far taller than the view, straight
      # down through the bar. Saying the edges again here is what puts them back.
      # AND IT IS INSISTED ON, which is a thing to do with evidence and not otherwise.
      #
      # The framework works out for itself which routines a frame spends its time in and keeps
      # those in the console's quick memory. It has 32K, this game wants more than that, and
      # something has to run from the cartridge at about two and a half times the price. Adding
      # sound tipped the balance: the mixer takes a few hundred bytes of that memory for its own
      # routine, and this was the routine that fell off the end.
      #
      # MEASURED, on the fixture floor: without this the cartridge went from thirty passes a
      # second to twenty the moment sound was switched on, with nothing playing. With it, thirty
      # either way. What it displaces instead is :remember_standing_thing, which measurement
      # says costs less.
      b.func(:draw_standing_thing, fast: true) do
        b.inside @screen.view_x, @screen.view_y, @screen.view_w, @screen.view_h do
          read_shape
          draw_strips if band_visible
        end
      end

      # ...and so is putting one on the queue, for the same reason and not for tidiness. It is
      # written once and wanted by a lamp and a guard alike, so inline it lands in the frame
      # twice — and the game loop had two thousand bytes of that quick memory to spare, which
      # two copies of this were enough to spend. Nothing about the game changes when that
      # happens except that all of it runs from the cartridge, at about two and a half times
      # the price.
      b.func(:remember_standing_thing) { remember_standing_thing }
      b.func(:draw_queue) { draw_queue }
    end

    # WORKING ROOM: where a thing is relative to the eye, and what that comes to on screen — a
    # picture, a size, and the strips it covers.
    #
    # Declared here rather than with the view's own, and only when a floor has something
    # standing in it. Not tidiness: the quick memory a variable lives in is the same quick
    # memory the framework keeps the busiest routines in, so twenty variables a floor never
    # reads are twenty variables' worth of room the ray walk does not get. It measured as a
    # frame's worth of difference on a floor with nothing standing in it.
    def declare_scratch
      # Where it stands from the eye.
      @rx = 0.0
      @ry = 0.0
      @fwd = 0.0
      @sideways = 0.0
      @scale = 0.0

      # What it comes to on screen.
      @shape = 0
      @pose = 0
      @cx = 0
      @theight = 0
      @ttop = 0

      # The strips it covers.
      @lstrip = 0
      @s0 = 0
      @s1 = 0
      @shows = 0

      # The queue.
      @seen = 0
      @at = 0

      # Drawing it.
      @pfirst = 0
      @plast = 0
      @ptop = 0
      @pbottom = 0
      @band_top = 0
      @band_bottom = 0
      @tex = 0.0
      @tstep = 0.0
      @tstrip = 0
      @tcol = 0
    end


    # A list used as a row of slots rather than as something that grows: made full at boot and
    # written by index from then on, so the start of a frame is one number set to nought rather
    # than a list emptied an item at a time.
    def slots(name)
      list = @b.list name, capacity: MOST_AT_ONCE
      MOST_AT_ONCE.times { list << 0 }
      list
    end

    # THE SCENERY, and every word of it is fixed while the cartridge is built: a piece stands in
    # the middle of its cell and stays there for the whole floor. So it is kept in tables, which
    # live in the cartridge, rather than in the game's own memory — a real floor holds a few
    # hundred pieces and none of them needs a place to change in.
    #
    # The one thing that does change is whether a piece is still THERE, because the things you
    # pick up are scenery too and a key you have taken must stop being drawn. That one fact is
    # kept by Pickups rather than here: it is a fact about the game, and this only asks.
    # ...and every floor's pieces end to end, reached by adding where this floor's begin. That
    # number was settled when the floor started and does not move while it is played.
    #
    # A piece stands in the middle of its cell, and wears the picture of whichever piece it is
    # (FloorTables keeps that once per kind of piece in a whole build).
    def declare_scenery
      pieces = every_floors_pieces
      return if pieces.empty? && @this_floor.tables.none?(:pieces)

      tables = @this_floor.tables
      @piece_x = tables.declare_items(:thing_x, slot: :piece_x, plus: 0.5) { |f| pieces_of(f).map { |p| p.x + 0.5 } }
      @piece_y = tables.declare_items(:thing_y, slot: :piece_y, plus: 0.5) { |f| pieces_of(f).map { |p| p.y + 0.5 } }
      @piece_shape = tables.declare_piece_rule(:thing_shape, pieces_of: ->(f) { pieces_of(f) }, width: :half) do |p|
        @things.position_of(p.picture)
      end
    end

    def pieces_of(floor) = floor.scenery&.pieces || []

    # A one-floor game has only the scenery it was handed.
    def every_floors_pieces
      return @scenery&.pieces || [] if @floors.nil?

      @floors.flat_map { |floor| floor.scenery&.pieces || [] }
    end

    # THE CLIP A GUARD LEAVES WHERE HE FALLS is a billboard like any other — one picture standing
    # in the middle of a cell — and the only thing about it that is not like a piece of scenery is
    # that the cartridge cannot know it is there. So its place is read from Pickups, which is
    # where the game puts it, and everything after that is the same road every other thing takes.
    #
    # A FLOOR WHOSE PICTURES DO NOT INCLUDE A CLIP DRAWS NONE, which is how a test that ships only
    # the guards' own pictures stays honest: the ammunition still works, there is simply nothing
    # to draw. A built game asks for the picture (see Pickups.pictures).
    # WHERE THE CLIP A GUARD LEFT IS DRAWN FROM. A floor whose pictures do not include a clip
    # draws none, which is how a test that ships only the guards' own pictures stays honest: the
    # ammunition still works, there is simply nothing to draw. A built game asks for the picture
    # (see Pickups.pictures).
    def declare_guard_drops
      return if @pickups.nil? || @pool.nil?

      # WHICH PICTURE, read by what he left — a clip from nearly everybody and a machine gun from
      # an SS. A cartridge whose pictures include neither draws nothing, which a build with no
      # data is: the ammunition still works, there is simply nothing to look at.
      shapes = @pickups.dropped_pictures.map { |picture| @things.position_of(picture) }
      return if shapes.compact.empty?

      @drop_shape = @b.table :guard_left, shapes.map { |at| at || 0 }, width: :half
    end

    def declare_guards
      return if @pool.nil?

      # WHICH WAY A GUARD IS POINTING, as this view counts angles. The original numbers its
      # directions counter-clockwise from east and this view runs its angles clockwise, because
      # its y grows down the screen — so the two run opposite ways and this is where they meet.
      @dir_angle = @b.table :guard_angle,
                            (0..Guards::NOWHERE).map { |n| (-n * (FP::TURN / Enemy::POSES)) % FP::TURN }
    end

    # --- putting one on the screen ---------------------------------------------------

    # A THING IN THE WORLD, TURNED INTO A PLACE ON THE SCREEN, and the first half of it: how far
    # in front of the eye it is, measured along the way the player is looking. That is what
    # decides its size — the same perspective divide the walls do, against the same distance the
    # walls are measured by, which is why it sits among them properly.
    def place(x, y, nudge)
      @rx = x - @player.x
      @ry = y - @player.y
      @fwd = @rx * @player.cos
      @fwd += @ry * @player.sin
      @fwd -= nudge
    end

    # ...and the second half, once something is known to be in front of you: how far to the SIDE
    # of the line you are looking down it is, divided by that same distance, is where it lands
    # across the screen. A standing thing is as wide as it is tall, so one size does for both.
    def size_on_screen
      @sideways = @ry * @player.cos
      @sideways -= @rx * @player.sin

      @scale = @wall_scale / @fwd
      @theight = (@scale + 0.5).to_i
      @cx = (@sideways * @scale).to_i + (@screen.view_w / 2)
      @ttop = eye_row - (@theight / 2)
    end

    # Where a picture starts and stops holding anything, both ways, and where its columns begin
    # in the row of them.
    def read_shape
      @pfirst = @first_column[@shape]
      @plast = @last_column[@shape]
      @ptop = @first_row[@shape]
      @pbottom = @last_row[@shape]
      @shape = @shape * FP::TEX
    end

    # IS ANY OF IT ON THE SCREEN AT ALL, asked of the art rather than of the square it sits in.
    #
    # A thing that lies on the floor is a picture of a clip in the bottom sixth of a square of
    # nothing, and the square is drawn centred on the eye line — so walk up to a clip and the
    # square grows until the clip itself is below the bottom edge. Without this the drawing
    # walks every strip of that square, down the whole height of the screen, and finds nothing:
    # the clip is invisible AND it costs about what the whole room costs. This is one
    # multiplication and two comparisons, once for the thing rather than once for each strip.
    def band_visible
      @band_top = @ttop + ((@theight * @ptop) / FP::TEX)
      @band_bottom = @ttop + ((@theight * (@pbottom + 1)) / FP::TEX)
      @band_top < @screen.screen_h && @band_bottom > 0
    end

    # --- the scenery -----------------------------------------------------------------

    # EVERY PIECE OF SCENERY ON THE FLOOR, once a frame. Almost all of them are behind you or
    # off to one side, and what they pay for that is the one comparison below: whether the piece
    # is in front of the eye at all. Everything dearer than that happens only for the ones that
    # can be seen.
    def look_at_scenery
      return if @piece_x.nil?

      @b.repeat(@this_floor.piece_count) { |piece| look_at_piece(piece) }
    end

    # One piece of scenery: the same billboard a guard is, with nothing to decide. Its picture
    # was settled while the cartridge was built, so there is no pose to work out.
    #
    # +piece+ IS THIS FLOOR'S OWN NUMBER, because that is what says whether it has been taken —
    # which is state a floor is played with. Reaching the tables of every floor's pieces adds
    # where this floor's begin.
    # IS IT EVEN WORTH LOOKING AT, asked before anything else and answered without arithmetic: a
    # lamp does not move, so which room it stands in was settled while the cartridge was built,
    # and whether that room is open to the player's was settled once for the whole floor at the
    # top of the frame. A table read, a list read and a comparison.
    #
    # WHAT IT REPLACES is the whole of `place` — two multiplications of numbers holding a fraction
    # and four more steps — done for every piece on the floor whether it could be seen or not.
    # There are 344 of them on the second floor and, wherever you stand on it, about sixteen are
    # in a room open to you.
    #
    # IT CANNOT HIDE ANYTHING YOU COULD SEE. Rooms in this game are joined only by doors — over
    # the whole first episode there is not one place where two rooms touch without one — so a
    # room you can see into is a room whose door is open, and an open door is exactly what makes
    # a room open here. The one other way in, a wall that slides, is dealt with where the rooms
    # are joined.
    def look_at_piece(piece)
      return look_closely_at_piece(piece) if @rooms.nil?

      at = @this_floor.piece(piece)
      look_closely_at_piece(piece) if @rooms.open?(@piece_room[at])
    end

    def look_closely_at_piece(piece)
      at = @this_floor.piece(piece)
      place(@piece_x[at], @piece_y[at], SCENERY_NUDGE)
      if @fwd > NEAREST
        # Asked here rather than first: a piece you have picked up is one of a few hundred, and
        # this way only the ones you could see pay for the question at all.
        if @pickups.still_there(piece)
          size_on_screen
          @shape = @piece_shape[at]
          @b.call :remember_standing_thing
        end
      end
    end

    # --- the guards ------------------------------------------------------------------

    # WAS HE REALLY PUT ON THE SCREEN? Written for every guard every frame, and it is the one
    # thing only the drawing can answer — a guard is where he is whatever the walls do, and this
    # is the only place that has walked the strips he covers and asked the walls about each one.
    #
    # SO IT IS KEPT RATHER THAN THROWN AWAY, and it is read twice on the pass after this one.
    # Whether the player can see him decides how well he shoots (a guard you have your eye on
    # misses more often, because you could be dodging — GuardMind#fire_at_player), and
    # whether the player's own shot considers him at all (GuardMind#consider_target). The
    # original hangs both off one flag in the same way, FL_VISABLE, set by the renderer where it
    # queues an actor to be drawn (wl_draw.cpp) and read in T_Shoot and in GunAttack.
    #
    # IT IS A PASS BEHIND, since the drawing runs after the shooting, and so is the original's
    # for exactly the same reason.
    #
    # THE MAN INSIDE THE MACHINE IS NOT LOOKED AT, on the one cartridge that has him.
    def look_at_guard(guard)
      return look_closely_at_guard(guard) unless @mind.behaviour.man_inside?

      look_closely_at_guard(guard) if guard.state != @mind.behaviour.inside
    end

    # WHAT IS THROWN IS PUT ON THE SCREEN LIKE ANYTHING ELSE STANDING IN THE ROOM. A rocket shows the
    # side it is flying toward or away from you, by the same arithmetic as a guard's eight poses.
    def look_at_something_thrown(shot)
      place(shot.x, shot.y, NUDGE)
      if @fwd > NEAREST
        size_on_screen
        calc_rotate(shot.dir)
        @shape = @thrown.shape_of[shot.row] + (@pose * @thrown.turns_of[shot.row])
        @b.call :remember_standing_thing
      end
    end

    # BJ HAS ONE PICTURE FOR EVERY WAY ROUND, and it is the side he shows a camera in front of him.
    def look_at_bj
      if @march.running == 1
        place(@march.x, @march.y, NUDGE)
        if @fwd > NEAREST
          size_on_screen
          @shape = @march.picture
          @b.call :remember_standing_thing
        end
      end
    end

    def look_closely_at_guard(guard)
      place(guard.x, guard.y, NUDGE)
      guard.shown = 0

      # Behind the eye, or all but touching it. Everything below costs something, and this one
      # comparison is what a guard on the far side of the floor pays.
      if @fwd > NEAREST
        size_on_screen
        pick_pose(guard)
        @b.call :remember_standing_thing
        if @shows == 1
          guard.shown = 1
          # HE HAS BEEN SEEN, and from here he thinks wherever he stands rather than only while
          # his room is open to yours. The original hangs this off the same fact and in the same
          # place — the drawing is the only thing that knows an actor was on the screen
          # (wl_draw.cpp sets `obj->active = ac_yes` where it decides to draw him). Without it a
          # guard across a courtyard you cannot walk into would stand frozen while you watched him.
          guard.awake = 1
        end
        # ...AND THE CLIP HE LEFT, if he is lying beside one, which costs almost nothing to put
        # here: a body never moves again, so the clip stands exactly where he does and the place
        # and the size are both worked out already. Only its picture differs.
        drop_clip(guard)
      end
    end

    def drop_clip(guard)
      return if @drop_shape.nil?

      if @pickups.still_dropped(guard)
        @shape = @drop_shape[guard.dropped]
        @b.call :remember_standing_thing
      end
    end

    # WHICH OF THE EIGHT PICTURES SHOWS: the angle between the way the guard is facing and the
    # way the player is standing from him, dropped into one of eight buckets.
    #
    # The angle from the player to the guard is not worked out again. The strips of this view
    # are one angle unit apart, so where the guard landed across the screen IS that angle, and
    # turning it half way round gives the angle from the guard back to the player. Half a bucket
    # is added first so that a boundary falls between two poses rather than on one, and a guard
    # looking straight at you does not flicker between two pictures as you sidestep.
    # A guard who is firing, or hurt, or falling over has ONE picture rather than eight — he is
    # doing something you see the same way from wherever you stand — so the state says whether
    # the answer above counts for anything at all.
    def pick_pose(guard)
      calc_rotate(guard.dir)
      @shape = @mind.picture_of[guard.state] + (@pose * @mind.turns_of[guard.state])
    end

    def calc_rotate(dir)
      @pose = @dir_angle[dir] - @player.angle
      @pose -= (@cx - (@screen.view_w / 2)) / FP::COLUMN_W
      @pose += (FP::TURN / 2) + (FP::TURN / (Enemy::POSES * 2))
      @pose = @pose % FP::TURN
      @pose = @pose / (FP::TURN / Enemy::POSES)
    end

    # --- what is on screen, furthest first -------------------------------------------

    # WHETHER TO QUEUE ONE AT ALL, in two questions of rising price: does any of its square fall
    # across the screen, and is any of that in front of the walls. Only what passes both is drawn
    # this frame, and only what is drawn takes a place in the queue.
    # +@shows+ IS LEFT BEHIND ON PURPOSE, and cleared here rather than inside the second test, so
    # that after this has run it says whether the thing was really put on the screen — off the
    # side, or behind a wall, and it is nought. A guard reads it to know he has been seen.
    def remember_standing_thing
      b = @b
      @shows = 0
      if covers_any_strips && in_front_of_walls
        add_to_queue
      end
    end

    # IS ANY OF IT IN FRONT OF THE WALLS? Walk the strips it covers until one is found where it
    # stands taller than the wall there, and give up at the first one that does.
    #
    # THIS IS WHAT KEEPS THE QUEUE SHORT, and the queue is short or the game loop leaves the
    # console's quick memory. Being in front of the eye and across the screen is a weak test: a
    # floor of the real game puts up to 327 things through it at once, because it says nothing
    # about walls, and a floor is mostly walls. Asking the walls as well takes that to 42 — the
    # rest are in rooms you cannot see into.
    #
    # It costs nothing in pixels: a thing that fails this draws nothing anywhere, because every
    # strip of it would meet the same test again on the way down. That only holds because the
    # things themselves no longer write that record — a wall wrote every number in it, and no
    # wall moves between here and the drawing.
    def in_front_of_walls
      @b.repeat(@s1 - @s0, stop_when: @shows == 1) do |step|
        @shows = 1 if @theight > @depth[@s0 + step]
      end
      @shows == 1
    end

    # ...and where it goes, which is what makes the drawing come out in order: the things
    # themselves turn up in whatever order the level lists them, so its place is found by moving
    # the nearer ones along one and dropping this one into the hole. That is dearer the longer
    # the queue gets, which is the other reason the two tests above are worth their price.
    #
    # A FULL QUEUE TURNS THE NEXT ONE AWAY, which is what the original does too.
    def add_to_queue
      b = @b
      if @seen < MOST_AT_ONCE
        @at = @seen - 1
        b.repeat(@seen, stop_when: @seen_height[@at] <= @theight) do
          @seen_height[@at + 1] = @seen_height[@at]
          @seen_across[@at + 1] = @seen_across[@at]
          @seen_shape[@at + 1] = @seen_shape[@at]
          @at -= 1
        end

        @seen_height[@at + 1] = @theight
        @seen_across[@at + 1] = @cx
        @seen_shape[@at + 1] = @shape
        @seen += 1
      end
    end

    # ...and then draw them, in that order. Where a thing lands and how tall it is were both
    # worked out while it was being looked at, so nothing is measured twice; where it starts up
    # the screen follows from its height, which is cheaper to work out again than to carry.
    def draw_queue
      @b.repeat(@seen) do |n|
        @theight = @seen_height[n]
        @cx = @seen_across[n]
        @shape = @seen_shape[n]
        @ttop = eye_row - (@theight / 2)
        @b.call :draw_standing_thing
      end
    end

    # --- drawing it ------------------------------------------------------------------

    # A STANDING THING IS A SQUARE the same size as a wall at its distance, so its width on
    # screen is its height, and it is drawn as strips of a picture exactly as a wall is.
    #
    # Only the strips that show are walked. A guard you are nearly standing on is hundreds of
    # pixels across and eighty of them at most are on screen, and one at the edge of the view is
    # mostly past it.
    # WHICH STRIPS OF THE SCREEN ITS SQUARE FALLS ACROSS, held to the ones that exist. If none
    # are left there is nothing to draw, and that is the test a thing off to the side of the view
    # is thrown out by before it ever reaches the queue.
    def covers_any_strips
      @lstrip = (@cx - (@theight / 2)) / FP::COLUMN_W
      @s0 = @lstrip
      @s0 = @s0.clamp(0, @screen.strips)
      @s1 = @lstrip + (@theight / FP::COLUMN_W)
      @s1 = @s1.clamp(0, @screen.strips)
      @s1 > @s0
    end

    def draw_strips
      b = @b
      if covers_any_strips
        # How far along the picture one strip carries, and where the first strip that shows
        # starts. One divide for the whole thing rather than one per strip.
        @tstep = (FP::TEX * FP::COLUMN_W).to_f / @theight.to_f
        @tex = (@s0 - @lstrip).to_f * @tstep

        b.repeat(@s1 - @s0) do |step|
          @tstrip = @s0 + step
          @tcol = @tex.to_i
          @tex += @tstep
          draw_strip
        end
      end
    end

    # One strip, if there is anything of the picture in it and no wall nearer in the way.
    #
    # THE EMPTY STRIPS ARE SKIPPED BY NAME. A guard fills about a third of the width of his
    # square, a lamp far less, and the rest is room showing through. Drawing those strips would
    # cost the walk down the screen for nothing at all.
    #
    # The wall's height is read and never written. What is drawn here is a picture with holes in
    # it, so it settles nothing about the strip for whatever comes next — and nothing needs it
    # to, because whatever comes next is nearer and paints over.
    def draw_strip
      if @tcol >= @pfirst && @tcol <= @plast && @theight > @depth[@tstrip]
        @b.draw_column_at :things, slice: @shape + @tcol, x: @screen.view_across(@tstrip * FP::COLUMN_W),
                                   top: @ttop, height: @theight, width: FP::COLUMN_W
      end
    end
  end
end
