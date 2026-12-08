# frozen_string_literal: true

module Wolf3D
  # THE MUSIC, PLAYED THROUGH THE WHOLE CHIP BY THE GAME ITSELF into the data pack (DataPack): every
  # song a whole build holds (Music::WHOLE_SONGS), which a trimmed build makes with
  # AdlibMusic#recording.
  #
  # AUDIOT keeps each track as a log of writes to the AdLib card's chip (AdlibMusic says the layout),
  # so this is that chip, all nine channels, as game code: VBlank's OPL2Track's arithmetic step for
  # step, its operators Opl2Routine's, making the samples OPL2Track makes at the computer's rate.
  # OPL2Track says what each step is and why; a change to one is a change to the other, and
  # test_floor_unpacking holds them together.
  #
  # Each song has a room of its own in music_samples, as long as its track runs in either release
  # (AdlibMusic::TICKS), at song_at, and its length in samples beside it in music_length: nought for
  # a song this copy lacks, which the shareware does for most.
  #
  # A SONG IS A PIECE OF ITS OWN (unpack_pieces): each is played from the copy and nothing another
  # song left, so VBlank builds this part once a song and may play the songs side by side, each on a
  # worker of its own, joining their rooms in order. The song is a number the routine reads as it
  # runs (one program plays every piece), and its room and its length are its pieces of the two
  # slots, written from nought.
  #
  # This file is game code (VBlank.require_game_file): an `if` on a number the routine reads is a
  # branch in it, and a number one method sets and another reads is one of its game_variables. The
  # chip's nine channels are lists with an item per channel, and its eighteen operators a bank of
  # Opl2Routine's, channel c's modulator operator 2c and its carrier 2c + 1: a write to the chip
  # names its channel or operator by a number the routine works out, and a step goes round the
  # channels in a loop, so each is written once in the routine, not once per channel.
  #
  # Must count every loop over channels, operators or samples with `repeat`, a loop as the routine
  # runs: a `while` on a plain number (`left = STEPS_PER_TICK; while left > 0`) is Ruby's, run as
  # the routine is built, and writes the body out once for each time round. AdlibUnpacking the same.
  class MusicUnpacking
    # The song being played (#render): how many samples of its room are written, and how long the
    # room is.
    game_variables :written, :room
    # Where the song's track is in AUDIOT (#find): whether this copy holds it, where its writes
    # start, and how many there are.
    game_variables :held, :from, :writes
    # What the whole chip shares, not one channel: how deep the tremolo and vibrato are (set by a
    # write to OPL2Track::DEPTHS), the steps played since the song began, which time both, and how
    # much quieter the tremolo makes an operator this tick (#start_tick).
    game_variables :tremolo_shift, :vibrato_shift, :steps, :tremor
    # Taking the nine channels' sum to a sample (#sample_of): the song's loudest sum, the scale that
    # takes it to the loudest sample, and the dither's noise, drawn afresh for each sample.
    game_variables :limit, :scale, :dither

    # The songs held, by their numbers in AUDIOT. Asked for as the routine is built, since Music
    # loads after this file.
    def self.numbers = Music::WHOLE_SONGS

    # Each song's room, in samples at the computer's rate.
    def self.rooms = numbers.map { |number| AdlibMusic::TICKS[number] * AdlibMusic::STEPS_PER_TICK }

    # Where each song's room starts in music_samples.
    def self.song_at = rooms.each_with_object([0]) { |room, starts| starts << (starts.last + room) }.first(numbers.length)

    # The pieces the part is built in, one a song.
    def self.unpack_pieces = numbers.length

    # The slots the music takes, declared on +slots+ (the data pack's): a song's room and its length
    # are its pieces of them.
    def self.declare(slots)
      slots.samples :music_samples, count: rooms.sum, pieces: rooms
      slots.numbers :music_length, count: numbers.length, width: :word, signed: false, pieces: numbers.length
    end

    # The chip's operators, two to a channel.
    OPERATORS = OPL2Track::CHANNELS * 2

    # Which operator of the eighteen each cell of the chip is, two to a channel, the modulator
    # first; NO_OPERATOR, a number past the last, where OPL2Track::CELLS has none.
    NO_OPERATOR = OPERATORS
    CELL_OPERATORS = (0...32).map do |cell|
      at = OPL2Track::CELLS[cell] or next NO_OPERATOR
      group = at / (OPL2Track::OPERATORS_PER_CHANNEL * 2)
      within = at % (OPL2Track::OPERATORS_PER_CHANNEL * 2)
      channel = (group * OPL2Track::OPERATORS_PER_CHANNEL) + (within % OPL2Track::OPERATORS_PER_CHANNEL)
      (channel * 2) + (within / OPL2Track::OPERATORS_PER_CHANNEL)
    end.freeze

    # OPL2Track::VIBRATO_SHAPE lifted above nought for a table of bytes, and how far.
    VIBRATO_LIFT = 2
    LIFTED_VIBRATO_SHAPE = OPL2Track::VIBRATO_SHAPE.map { |shape| shape + VIBRATO_LIFT }.freeze

    # The chip's nine channels, one list of each with an item per channel.
    Channels = Struct.new(
      # What the track wrote to the channel's registers: its frequency number in two parts, its
      # octave, whether its key is down, how much of the modulator feeds back into itself, and
      # whether the two operators are heard added together rather than one bending the other.
      :low_pitch, :high_pitch, :block, :key, :feedback, :additive,
      # The modulator's last two samples, which its feedback adds up.
      :last, :before_last
    )

    # +b+ is the piece's builder, +copy+, +pack+ and +release+ what `fill_from_copy` hands it, and
    # +song+ the piece: the song's place in MusicUnpacking.numbers.
    def initialize(b, copy, pack, release, song)
      @b = b
      @copy = copy
      @pack = pack
      @release = release
      @song = song
    end

    def fill
      @head = @copy.file("AUDIOHED.#{@release}")
      @audio = @copy.file("AUDIOT.#{@release}")
      @numbers = @b.table(:music_number, self.class.numbers, width: :byte)
      @rooms = @b.table(:music_room, self.class.rooms, width: :word)
      @loudest = @b.table(:music_loudest, AdlibMusic::LOUDEST, width: :half)
      @samples = @pack[:music_samples].piece(@song)
      @cell_operators = @b.table(:music_cell_operator, CELL_OPERATORS, width: :byte)
      @vibrato_shape = @b.table(:music_vibrato_shape, LIFTED_VIBRATO_SHAPE, width: :byte)
      @chip = Opl2Routine.new(@b, :music_chip, OPL2Track::CLOCK, count: OPERATORS)
      @channels = Channels.new(*Channels.members.map do |field|
        @b.list(:"_music_channel_#{field}", capacity: OPL2Track::CHANNELS, full_of: 0)
      end)
      @written = 0
      @room = 0

      @held = false
      @from = 0
      @writes = 0

      @tremolo_shift = 0
      @vibrato_shift = 0
      @steps = 0
      @tremor = 0

      @limit = 0
      @scale = 0
      @dither = 0
      render
    end

    private

    # THE SONG into its room: each write, then its wait in ticks, as OPL2Track#render. What is left
    # of the room is counted and stays nought.
    def render
      @written = 0
      @room = @rooms[@song]
      find
      if @held
        set_up
        play_writes
      end
      @pack[:music_length].piece(@song)[0] = @written
      @copy.count_written @room - @written
    end

    # WHERE THE TRACK'S WRITES ARE, into @from, and how many, into @writes: AdlibMusic#writes. @held
    # is false for a track this copy lacks, and for one whose length would lie outside AUDIOT, which
    # only a damaged copy has. A log running past the end of AUDIOT is cut to the writes there.
    def find
      chunk = AdlibMusic::FIRST_CHUNK + @numbers[@song]
      @held = false
      if chunk + 1 < @head.size / 4
        @from = @head.word(4 * chunk)
        if (@from >= 0) && (@from + AdlibMusic::LENGTH_BYTES <= @audio.size)
          @writes = @audio.half(@from)
          rest = @audio.size - @from - AdlibMusic::LENGTH_BYTES
          @writes = rest if @writes > rest
          @writes /= AdlibMusic::WRITE_BYTES
          @from += AdlibMusic::LENGTH_BYTES
          @held = true if @writes > 0
        end
      end
    end

    # The chip as OPL2Track.new leaves it, and the scale its samples are taken to the byte by:
    # OPL2Track#render at the computer's rate, a step a sample.
    def set_up
      @channels.each { |list| list.fill 0 }
      @b.repeat(OPERATORS) { |op| @chip.reset(op) }
      @tremolo_shift = OPL2::TREMOLO_SHIFT
      @vibrato_shift = OPL2Track::VIBRATO_SHIFT
      @steps = 0
      @dither = OPL2Track::DITHER_SEED
      @limit = @loudest[@numbers[@song]]
      @scale = (OPL2Track::LOUDEST_SAMPLE << OPL2Track::SCALE_BITS) / @limit
    end

    # OPL2Track#play: each write, then a tick of steps for each tick of its wait.
    def play_writes
      write = 0
      while write < @writes
        at = @from + (write * AdlibMusic::WRITE_BYTES)
        write_register(@audio.byte(at), @audio.byte(at + 1))
        wait = @audio.half(at + 2)
        while wait > 0
          start_tick
          @b.repeat(AdlibMusic::STEPS_PER_TICK) { play_step }
          wait -= 1
        end
        write += 1
      end
    end

    # OPL2Track#write, for register +number+ and +byte+, two bytes of the log.
    def write_register(number, byte)
      if number == OPL2Track::DEPTHS
        @tremolo_shift = OPL2::TREMOLO_SHIFT
        @tremolo_shift = OPL2Track::DEEP_TREMOLO_SHIFT if (byte & OPL2Track::DEEP_TREMOLO) != 0
        @vibrato_shift = OPL2Track::VIBRATO_SHIFT
        @vibrato_shift = OPL2Track::DEEP_VIBRATO_SHIFT if (byte & OPL2Track::DEEP_VIBRATO) != 0
      elsif (number >= OPL2Track::LOW_PITCH) && (number < OPL2Track::LOW_PITCH + OPL2Track::CHANNELS)
        c = number - OPL2Track::LOW_PITCH
        @channels.low_pitch[c] = byte
        retune(c)
      elsif (number >= OPL2Track::KEY) && (number < OPL2Track::KEY + OPL2Track::CHANNELS)
        write_key(number - OPL2Track::KEY, byte)
      elsif (number >= OPL2Track::CONNECTION) && (number < OPL2Track::CONNECTION + OPL2Track::CHANNELS)
        c = number - OPL2Track::CONNECTION
        @channels.additive[c] = byte & 1
        @channels.feedback[c] = (byte >> 1) & 7
      else
        write_operator(number, byte)
      end
    end

    # OPL2Track::Channel#key= for channel +c+.
    def write_key(c, byte)
      @channels.block[c] = (byte >> 2) & 7
      @channels.high_pitch[c] = byte & 3
      retune(c)
      key = (byte >> 5) & 1
      if key != @channels.key[c]
        @channels.key[c] = key
        if key == 1
          @chip.key_on(c * 2)
          @chip.key_on((c * 2) + 1)
        else
          @chip.key_off(c * 2)
          @chip.key_off((c * 2) + 1)
        end
      end
    end

    # OPL2Track::Channel#retune for channel +c+.
    def retune(c)
      fnum = (@channels.high_pitch[c] << 8) | @channels.low_pitch[c]
      block = @channels.block[c]
      @chip.tune(c * 2, block, fnum)
      @chip.tune((c * 2) + 1, block, fnum)
    end

    # OPL2Track#write_operator: the operator the cell names, if any.
    def write_operator(number, byte)
      which = @cell_operators[number & 0x1f]
      @chip.write_register(which, number & 0xe0, byte) if which < OPERATORS
    end

    # OPL2Track#start_tick.
    def start_tick
      count = (@steps / OPL2Track::TREMOLO_STEPS) % (2 * OPL2::TREMOLO_PEAK)
      count = (2 * OPL2::TREMOLO_PEAK) - count if count >= OPL2::TREMOLO_PEAK
      @tremor = count >> @tremolo_shift
      shape = @vibrato_shape[(@steps / OPL2Track::VIBRATO_STEPS) & 7] - VIBRATO_LIFT
      @b.repeat(OPERATORS) { |op| @chip.vibrate(op, shape, @vibrato_shift) }
    end

    # ONE STEP OF THE NINE CHANNELS, which at the computer's rate is one sample, written into the
    # song's room: OPL2Track#play's step and OPL2Track#sample_of.
    def play_step
      sum = 0
      @b.repeat(OPL2Track::CHANNELS) do |c|
        sum += step_channel(c) if @chip.sounding?(c * 2) || @chip.sounding?((c * 2) + 1)
      end
      @steps += 1
      if @written < @room
        @samples[@written] = sample_of(sum)
        @copy.count_written 1
        @written += 1
      end
    end

    # OPL2Track::Channel#step for channel +c+.
    def step_channel(c)
      modulator = c * 2
      carrier = modulator + 1
      additive = @channels.additive[c]
      out = 0
      if @chip.sounding?(modulator)
        bend = 0
        feedback = @channels.feedback[c]
        last = @channels.last[c]
        bend = (last + @channels.before_last[c]) >> (OPL2Track::FEEDBACK_SHIFT - feedback) if feedback != 0
        out = @chip.step(modulator, bend, @tremor)
        @channels.before_last[c] = last
        @channels.last[c] = out
      end
      heard = 0
      if @chip.sounding?(carrier)
        bend = out
        bend = 0 if additive == 1
        heard = @chip.step(carrier, bend, @tremor)
      end
      heard += out if additive == 1
      heard
    end

    # OPL2Track#sample_of.
    def sample_of(sum)
      value = sum
      value = @limit if value > @limit
      value = 0 - @limit if value < 0 - @limit
      noise = next_dither
      noise -= next_dither
      ((value * @scale) + noise + (1 << (OPL2Track::SCALE_BITS - 1))) >> OPL2Track::SCALE_BITS
    end

    # The next step of OPL2Track's dither, OPL2Track#draw_dither.
    def next_dither
      @dither = ((@dither * OPL2Track::DITHER_MULTIPLIER) + OPL2Track::DITHER_INCREMENT) & OPL2Track::DITHER_MASK
      @dither
    end
  end
end
