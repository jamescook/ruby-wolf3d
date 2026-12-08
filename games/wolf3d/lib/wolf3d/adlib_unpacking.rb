# frozen_string_literal: true

module Wolf3D
  # THE ADLIB EFFECTS, PLAYED THROUGH THE CHIP BY THE GAME ITSELF into the data pack (DataPack):
  # the knife, the pickups, the locked door, the tally's sounds, which Sounds makes into samples
  # for a trimmed build (AdlibSounds#recording).
  #
  # AUDIOT keeps each as a recipe for the AdLib card's chip (AdlibSounds says the layout), so this
  # is that chip, one channel of it, as game code: AdlibEffectPlayer's arithmetic step for step, its
  # operators Opl2Routine's, and making the samples AdlibEffectPlayer makes. It and VBlank's OPL2 say
  # what each step is and why; a change to one is a change to the other, and test_floor_unpacking
  # holds them together.
  #
  # Each effect has a room of its own in adlib_samples, ROOM_SAMPLES long, at EFFECT_AT, signed samples at
  # AdlibEffectPlayer::RENDER_RATE with nought after it ends, and three numbers beside: its length in samples
  # (nought for an effect this copy lacks, or one that makes no sound), the frames its notes last
  # and its priority, which are AdlibSounds::Recording's.
  #
  # This file is game code (VBlank.require_game_file): an `if` on a number the routine reads is a
  # branch in it, and a number one method sets and another reads is one of its game_variables.
  class AdlibUnpacking
    # The effect being played (#render): how many samples of its room are written, how many reach
    # its last sound, and how long the room is.
    game_variables :written, :length, :room
    # The effect's header in AUDIOT (#find; wolf4sdl: id_sd.h, AdLibSound's length, priority and
    # block): whether this copy holds it, where it starts, how many notes it has, its priority and
    # its octave.
    game_variables :held, :from, :notes, :priority, :block
    # The chip as it plays (#play_sample, #key_note): its samples so far, which time the tremolo,
    # the sum of the samples being averaged and how many it holds, and how much quieter the tremolo
    # makes an operator this tick.
    game_variables :clock, :sum, :in_sum, :tremor

    # The effects held, in Sounds' order, by their numbers in AUDIOT.
    # Asked for as the routine is built, since Sounds loads after this file.
    def self.numbers = Sounds::ADLIB_EFFECT_NUMBERS.values

    # EACH EFFECT'S ROOM_SAMPLES, in samples: how long it runs through the chip, its fade included, counted
    # off the copies with AdlibEffectPlayer (the original's source does not say; both releases keep the same
    # effects). Spear keeps other effects and will want a list of its own.
    ROOM_SAMPLES = [429, 2478, 5884, 4572, 3275, 8216, 3223, 7963, 8064, 6057, 11_107, 14_099, 16_038, 3078, 12_186,
            11_255, 8529, 8977, 9633].freeze
    EFFECTS = ROOM_SAMPLES.length

    # Where each effect's room starts in adlib_samples.
    EFFECT_AT = ROOM_SAMPLES.each_with_object([0]) { |room, starts| starts << (starts.last + room) }.first(EFFECTS).freeze

    # An operator's five registers are two bytes each in the instrument, the modulator's first, in
    # INSTRUMENT_REGISTERS' order.
    INSTRUMENT_BYTE = 6
    INSTRUMENT_REGISTERS = [OPL2::CHAR_REGISTER, OPL2::SCALE_REGISTER, OPL2::ATTACK_REGISTER, OPL2::SUSTAIN_REGISTER,
                            OPL2::WAVE_REGISTER].freeze
    BLOCK_BYTE = 22

    # The effects play on one channel of the chip, its two operators the chip routine's first two.
    MODULATOR = 0
    CARRIER = 1

    # The slots the effects take, declared on +slots+ (the data pack's).
    def self.declare(slots)
      slots.samples :adlib_samples, count: ROOM_SAMPLES.sum
      slots.numbers :adlib_length, count: EFFECTS, width: :half, signed: false
      slots.numbers :adlib_note_frames, count: EFFECTS, width: :half, signed: false
      slots.numbers :adlib_priority, count: EFFECTS, width: :half, signed: false
    end

    # +b+ is the routine's builder, and +copy+, +pack+ and +release+ what `fill_from_copy` hands it.
    def initialize(b, copy, pack, release)
      @b = b
      @copy = copy
      @pack = pack
      @release = release
    end

    def fill
      @head = @copy.file("AUDIOHED.#{@release}")
      @audio = @copy.file("AUDIOT.#{@release}")
      @numbers = @b.table(:adlib_number, self.class.numbers, width: :byte)
      @rooms = @b.table(:adlib_room, ROOM_SAMPLES, width: :half)
      @effect_at = @b.table(:adlib_effect_at, EFFECT_AT, width: :word)
      @chip = Opl2Routine.new(@b, :adlib_chip, OPL2::NATIVE_CLOCK, count: CARRIER + 1)
      @written = 0
      @length = 0
      @room = 0

      @held = false
      @from = 0
      @notes = 0
      @priority = 0
      @block = 0

      @clock = 0
      @sum = 0
      @in_sum = 0
      @tremor = 0
      @b.repeat(EFFECTS) { |effect| render(effect) }
    end

    private

    # EFFECT +effect+ (its place in AdlibUnpacking.numbers) into its room: each note for a tick of the chip's
    # samples, then the fade until the carrier is quiet, as AdlibEffectPlayer#render. What is left of the room
    # is counted and stays nought.
    def render(effect)
      @written = 0
      @length = 0
      @room = @rooms[effect]
      find(effect)
      if @held
        set_up(MODULATOR)
        set_up(CARRIER)
        @clock = 0
        @sum = 0
        @in_sum = 0
        play_notes(effect)
        play_tail(effect)
        @pack[:adlib_length][effect] = @length
        if @length > 0
          @pack[:adlib_note_frames][effect] = ((@notes * AdlibSounds::FRAMES_PER_SECOND) +
                                               AdlibEffectPlayer::TICKS_PER_SECOND - 1) / AdlibEffectPlayer::TICKS_PER_SECOND
          @pack[:adlib_priority][effect] = @priority
        end
      end
      @copy.count_written @room - @written
    end

    # WHERE THE EFFECT IS, into @from, with how many notes it has and its priority: AUDIOHED's
    # offset for its chunk, as AdlibSounds#effect finds it. @held is false for an effect this copy
    # lacks, and for one whose header would lie outside AUDIOT, which only a damaged copy has. A
    # count of notes running past the end of AUDIOT is cut to what is there.
    def find(effect)
      chunk = AdlibSounds::FIRST_CHUNK + @numbers[effect]
      @held = false
      if chunk + 1 < @head.size / 4
        @from = @head.word(4 * chunk)
        next_chunk = @head.word((4 * chunk) + 4)
        if (@from >= 0) && (next_chunk - @from >= AdlibSounds::HEADER_BYTES) &&
           (@from + AdlibSounds::HEADER_BYTES <= @audio.size)
          @held = true
          @notes = @audio.word(@from)
          rest = @audio.size - @from - AdlibSounds::HEADER_BYTES
          @notes = rest if (@notes < 0) || (@notes > rest)
          @priority = @audio.half(@from + 4)
          @block = @audio.byte(@from + BLOCK_BYTE) & 7
        end
      end
    end

    # Operator +op+ (MODULATOR or CARRIER, which is also its side of each register pair in the
    # instrument) as the instrument sets it, at the effect's block: AdlibEffectPlayer#operator_of.
    def set_up(op)
      at = @from + INSTRUMENT_BYTE + op
      @chip.reset(op)
      INSTRUMENT_REGISTERS.each_with_index do |kind, n|
        @chip.write_register(op, kind, @audio.byte(at + (2 * n)))
      end
      @chip.tune(op, @block, 0)
    end

    def play_notes(effect)
      tick = 0
      while tick < @notes
        key_note(@audio.byte(@from + AdlibSounds::HEADER_BYTES + tick))
        @b.repeat(AdlibEffectPlayer::NATIVE_SAMPLES_PER_TICK) { play_sample(effect) }
        tick += 1
      end
    end

    def play_tail(effect)
      @chip.key_off(MODULATOR)
      @chip.key_off(CARRIER)
      left = AdlibEffectPlayer::TAIL_SAMPLES
      quiet = @chip.quiet?(CARRIER)
      while left > 0 && !quiet
        play_sample(effect)
        left -= 1
        quiet = @chip.quiet?(CARRIER)
      end
    end

    # A tick's byte: the tremolo for the tick, then the key down at that pitch, or up for nought.
    # AdlibEffectPlayer#key_note.
    def key_note(note)
      count = (@clock >> 6) % (2 * OPL2::TREMOLO_PEAK)
      count = (2 * OPL2::TREMOLO_PEAK) - count if count >= OPL2::TREMOLO_PEAK
      @tremor = count >> OPL2::TREMOLO_SHIFT
      if note == 0
        @chip.key_off(MODULATOR)
        @chip.key_off(CARRIER)
      else
        [MODULATOR, CARRIER].each do |operator|
          @chip.tune(operator, @block, note)
          @chip.key_on(operator)
        end
      end
    end

    # ONE OF THE CHIP'S SAMPLES, and every seventh time the average of seven written into the
    # effect's room: AdlibEffectPlayer#play_sample. A sample that is not nought moves the effect's length on to
    # it, so the length ends at the last sound.
    def play_sample(effect)
      bend = 0
      bend = @chip.step(MODULATOR, 0, @tremor) if @chip.sounding?(MODULATOR)
      @sum += @chip.step(CARRIER, bend, @tremor) if @chip.sounding?(CARRIER)
      @clock += 1
      @in_sum += 1
      if @in_sum == AdlibEffectPlayer::RATE_DIVIDER
        value = ((((@sum + AdlibEffectPlayer::FULL_SUM) * AdlibEffectPlayer::FULL_SAMPLE) + (AdlibEffectPlayer::FULL_SUM / 2)) / AdlibEffectPlayer::FULL_SUM) -
                AdlibEffectPlayer::FULL_SAMPLE
        if @written < @room
          @pack[:adlib_samples][@effect_at[effect] + @written] = value
          @copy.count_written 1
          @written += 1
          @length = @written if value != 0
        end
        @sum = 0
        @in_sum = 0
      end
    end
  end
end
