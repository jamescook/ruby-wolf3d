# frozen_string_literal: true

module Wolf3D
  # OPL2::OPERATOR AS GAME CODE, for the data pack's routine: AdlibUnpacking plays the effects
  # through it and MusicUnpacking the music. Each method is OPL2::Operator's of the same name, step
  # for step, reading OPL2's tables and the clock's; VBlank's OPL2 says what each step is and why.
  #
  # A BANK OF OPERATORS, each field a list with an item per operator, and every method takes the
  # operator's number: one the routine works out as it runs (the operator a write to the chip
  # names, the channel a loop is on) or one written in. So the routine holds each method once
  # however many operators it plays, and a loop over them is a loop as it runs, never the method
  # written out once for each.
  #
  # This file is game code (VBlank.require_game_file): an `if` on a number the routine reads is a
  # branch in it.
  class Opl2Routine
    # One list of each, an item per operator.
    Operators = Struct.new(
      # The pitch the operator's channel is set to (#tune): its octave and its frequency number.
      :block, :fnum,
      # The settings written to the chip's CHAR_REGISTER: tremolo and vibrato on or off, whether the
      # envelope holds at the sustain level while the key is down, whether the rates follow the key,
      # and the frequency multiple, kept doubled so the half setting stays whole.
      :tremolo, :vibrato, :holds_sustain, :key_scale_rate, :doubled_multiple,
      # The settings written to SCALE_REGISTER, ATTACK_REGISTER, SUSTAIN_REGISTER and WAVE_REGISTER:
      # how quiet the operator is and how much quieter higher notes get, the envelope's four rates and
      # levels, and which of the four waves it plays.
      :level, :key_scale, :attack, :decay, :sustain, :release, :wave,
      # Worked out from the pitch and the settings by #retune, so #step does not work them out each
      # sample: how far the phase moves a sample, the chip's rate of the attack, how fast decay and
      # release fall, and how much quieter the key makes the operator.
      :step, :attack_rate, :decay_fall, :release_fall, :scale_loss,
      # The envelope as it moves (#move_envelope): its stage and how quiet it is now.
      :stage, :loss,
      # Where an attack is in the chip's own count (#rise): the share of a chip sample not yet
      # stepped, the samples stepped since the key went down, and the chip's slower timer.
      :native_clock, :chip_samples, :chip_timer,
      # Where the operator is in its wave.
      :phase
    )

    # OPL2::ATTACK_STEP_SHIFTS in one row, four for each of a rate's low two bits.
    ATTACK_SHIFTS = Ractor.make_shareable(OPL2::ATTACK_STEP_SHIFTS.flatten)

    # +b+ is the routine's builder. +prefix+ names this chip's tables and lists apart from any
    # other's, +clock+ (OPL2.clock) is how often #step is called, and +count+ how many operators the
    # bank holds.
    def initialize(b, prefix, clock, count:)
      @b = b
      @sine = @b.table(:"#{prefix}_sine", OPL2::SINE, width: :half)
      @gain = @b.table(:"#{prefix}_gain", OPL2::GAIN, width: :half)
      @fall = @b.table(:"#{prefix}_fall", clock.fall, width: :word)
      @attack_shifts = @b.table(:"#{prefix}_attack_shift", ATTACK_SHIFTS, width: :byte)
      @doubled_multiples = @b.table(:"#{prefix}_doubled_multiple", OPL2::DOUBLED_MULTIPLES, width: :byte)
      @key_scale_loss = @b.table(:"#{prefix}_key_scale_loss", OPL2::KEY_SCALE_LOSS, width: :half)
      @phase_ratio = clock.phase_ratio
      @native_steps = clock.native_steps
      @ops = Operators.new(*Operators.members.map do |field|
        @b.list(:"_#{prefix}_#{field}", capacity: count, full_of: 0)
      end)
    end

    # OPL2::Operator#initialize for operator +op+: every register nought and the key up.
    def reset(op)
      @ops.block[op] = 0
      @ops.fnum[op] = 0

      @ops.tremolo[op] = 0
      @ops.vibrato[op] = 0
      @ops.holds_sustain[op] = 0
      @ops.key_scale_rate[op] = 0
      @ops.doubled_multiple[op] = OPL2::DOUBLED_MULTIPLES[0]

      @ops.level[op] = 0
      @ops.key_scale[op] = 0
      @ops.attack[op] = 0
      @ops.decay[op] = 0
      @ops.sustain[op] = 0
      @ops.release[op] = 0
      @ops.wave[op] = 0

      @ops.step[op] = 0
      @ops.attack_rate[op] = 0
      @ops.decay_fall[op] = 0
      @ops.release_fall[op] = 0
      @ops.scale_loss[op] = 0

      @ops.stage[op] = OPL2::OFF
      @ops.loss[op] = OPL2::SILENT << OPL2::ENVELOPE_BITS
      @ops.native_clock[op] = 0
      @ops.chip_samples[op] = 0
      @ops.chip_timer[op] = 0

      @ops.phase[op] = 0
      retune(op)
    end

    # A WRITE OF +value+ TO ONE OF OPERATOR +op+'S FIVE REGISTERS, +kind+ being which (OPL2's
    # CHAR_REGISTER and the rest), either of them a number or one the routine read:
    # OPL2::Operator#char= and the four after it.
    def write_register(op, kind, value)
      register = value
      if kind == OPL2::CHAR_REGISTER
        @ops.tremolo[op] = (register >> 7) & 1
        @ops.vibrato[op] = (register >> 6) & 1
        @ops.holds_sustain[op] = (register >> 5) & 1
        @ops.key_scale_rate[op] = (register >> 4) & 1
        @ops.doubled_multiple[op] = @doubled_multiples[register & 0x0f]
      elsif kind == OPL2::SCALE_REGISTER
        @ops.key_scale[op] = register >> 6
        @ops.level[op] = (register & 0x3f) * OPL2::LEVEL_STEPS
      elsif kind == OPL2::ATTACK_REGISTER
        @ops.attack[op] = register >> 4
        @ops.decay[op] = register & 0x0f
      elsif kind == OPL2::SUSTAIN_REGISTER
        @ops.release[op] = register & 0x0f
        sustain = register >> 4
        @ops.sustain[op] = (sustain * OPL2::SUSTAIN_STEPS) << OPL2::ENVELOPE_BITS
        @ops.sustain[op] = OPL2::LOWEST_SUSTAIN << OPL2::ENVELOPE_BITS if sustain == OPL2::LOWEST_SUSTAIN_LEVEL
      elsif kind == OPL2::WAVE_REGISTER
        @ops.wave[op] = register & 3
      end
      retune(op)
    end

    # OPL2::Operator#tune.
    def tune(op, block, fnum)
      @ops.block[op] = block
      @ops.fnum[op] = fnum
      retune(op)
    end

    # OPL2::Operator#key_on.
    def key_on(op)
      stage = @ops.stage[op]
      if stage == OPL2::OFF || stage == OPL2::RELEASE
        @ops.phase[op] = 0
        @ops.chip_samples[op] = 0
        @ops.chip_timer[op] = 0
        @ops.native_clock[op] = 0
        if @ops.attack[op] == OPL2::FASTEST_REGISTER
          @ops.stage[op] = OPL2::DECAY
          @ops.loss[op] = 0
        else
          # The attack goes on from the loss the operator has: a note struck again while the last
          # is dying away rises from where it is.
          @ops.loss[op] = OPL2::SILENT << OPL2::ENVELOPE_BITS if stage == OPL2::OFF
          @ops.stage[op] = OPL2::ATTACK
        end
      end
    end

    def key_off(op)
      @ops.stage[op] = OPL2::RELEASE if @ops.stage[op] != OPL2::OFF
    end

    # OPL2::Operator#vibrate.
    def vibrate(op, shape, shift)
      if @ops.vibrato[op] == 1
        fnum = @ops.fnum[op]
        @ops.step[op] = phase_step(op, fnum + (((fnum >> 7) * shape) >> shift))
      end
    end

    # Whether operator +op+ is sounding at all: its envelope is not off.
    def sounding?(op) = @ops.stage[op] != OPL2::OFF

    # OPL2::Operator#quiet?.
    def quiet?(op)
      @ops.stage[op] == OPL2::OFF || (@ops.loss[op] >> OPL2::ENVELOPE_BITS) + @ops.level[op] >= OPL2::QUIET
    end

    # ONE SAMPLE OF OPERATOR +op+, bent by +bend+ of the sine's places and +tremor+ quieter where
    # its tremolo is on: OPL2::Operator#step.
    def step(op, bend, tremor)
      half = OPL2::SINE_PLACES / 2
      move_envelope(op)
      phase = (@ops.phase[op] + @ops.step[op]) & OPL2::PHASE_MASK
      @ops.phase[op] = phase
      loss = (@ops.loss[op] >> OPL2::ENVELOPE_BITS) + @ops.level[op] + @ops.scale_loss[op]
      loss += tremor if @ops.tremolo[op] == 1
      loss = OPL2::SILENT if loss > OPL2::SILENT
      place = ((phase >> OPL2::PHASE_FRACTION_BITS) + bend) & (OPL2::SINE_PLACES - 1)
      shape = @ops.wave[op]
      wave = 0
      if shape == 0
        wave = @sine[place]
      elsif shape == 1
        wave = @sine[place] if place < half
      elsif shape == 2
        wave = @sine[place & (half - 1)]
      elsif (place & (half / 2)) == 0
        wave = @sine[place & (half - 1)]
      end
      (wave * @gain[loss]) >> OPL2::GAIN_BITS
    end

    private

    # OPL2::Operator#retune.
    def retune(op)
      block = @ops.block[op]
      fnum = @ops.fnum[op]
      @ops.step[op] = phase_step(op, fnum)
      key_code = (block * 2) | ((fnum >> 9) & 1)
      offset = key_code >> 2
      offset = key_code if @ops.key_scale_rate[op] == 1
      @ops.attack_rate[op] = rate(@ops.attack[op], offset)
      @ops.decay_fall[op] = @fall[rate(@ops.decay[op], offset)]
      @ops.release_fall[op] = @fall[rate(@ops.release[op], offset)]
      @ops.scale_loss[op] = scale_loss(op)
    end

    # OPL2::Operator#phase_step.
    def phase_step(op, fnum)
      ((((fnum << @ops.block[op]) * @phase_ratio) >> OPL2::PHASE_RATIO_BITS) * @ops.doubled_multiple[op]) >> 1
    end

    # The chip's rate for a register's setting, +offset+ from the key: OPL2::Operator#rate.
    def rate(setting, offset)
      rate = 0
      if setting > 0
        rate = (setting * 4) + offset
        rate = OPL2::RATES - 1 if rate > OPL2::RATES - 1
      end
      rate
    end

    # OPL2::Operator#scale_loss.
    def scale_loss(op)
      key_scale = @ops.key_scale[op]
      cut = @key_scale_loss[@ops.fnum[op] >> 6] - (OPL2::KEY_SCALE_OCTAVE * (OPL2::TOP_BLOCK - @ops.block[op]))
      cut = 0 if cut < 0
      if key_scale == 0
        cut = 0
      elsif key_scale == 1
        cut >>= 1
      elsif key_scale == 2
        cut >>= 2
      end
      cut
    end

    # OPL2::Operator#move_envelope.
    def move_envelope(op)
      silent = OPL2::SILENT << OPL2::ENVELOPE_BITS
      stage = @ops.stage[op]
      if stage == OPL2::ATTACK
        rise(op)
      elsif stage == OPL2::DECAY
        sustain = @ops.sustain[op]
        fall_toward(op, sustain, @ops.decay_fall[op])
        @ops.stage[op] = OPL2::SUSTAIN if @ops.loss[op] >= sustain
      elsif stage == OPL2::SUSTAIN
        if @ops.holds_sustain[op] == 0
          fall_toward(op, silent, @ops.release_fall[op])
          @ops.stage[op] = OPL2::OFF if @ops.loss[op] >= silent
        end
      elsif stage == OPL2::RELEASE
        fall_toward(op, silent, @ops.release_fall[op])
        @ops.stage[op] = OPL2::OFF if @ops.loss[op] >= silent
      end
    end

    # OPL2::Operator#rise: the chip's own samples of an attack that fall within one of the routine's.
    def rise(op)
      if @ops.attack_rate[op] >= OPL2::SLOWEST_RATE
        native = @ops.native_clock[op] + @native_steps
        while native >= OPL2::NATIVE_STEP_ONE && @ops.stage[op] == OPL2::ATTACK
          native -= OPL2::NATIVE_STEP_ONE
          attack_step(op)
        end
        @ops.native_clock[op] = native
      end
    end

    # OPL2::Operator#attack_step.
    def attack_step(op)
      high = @ops.attack_rate[op] >> 2
      low = @ops.attack_rate[op] & 3
      place = @ops.chip_samples[op]
      @ops.chip_samples[op] = place + 1
      if high >= OPL2::ATTACK_FASTEST_HIGH
        @ops.loss[op] = 0
        @ops.stage[op] = OPL2::DECAY
      else
        shift = 0
        if high < OPL2::ATTACK_EACH_SAMPLE_HIGH
          shift = attack_shift_for_slow_rates(op, high, low, place)
        else
          shift = attack_shift_for_fast_rates(high, low, place)
        end
        take_attack_step(op, shift) if shift != 0
      end
    end

    # What one step of the envelope generator takes off the loss, +shift+ times as much as at its
    # least, and the decay once nothing is left.
    def take_attack_step(op, shift)
      now = @ops.loss[op] >> OPL2::ENVELOPE_BITS
      loss = now - ((((now + 1) << shift) + 15) >> 4)
      if loss > 0
        @ops.loss[op] = loss << OPL2::ENVELOPE_BITS
      else
        @ops.loss[op] = 0
        @ops.stage[op] = OPL2::DECAY
      end
    end

    # OPL2::Operator#attack_shift_for_slow_rates.
    def attack_shift_for_slow_rates(op, high, low, place)
      shift = 0
      if (place & 1) == 1
        timer = @ops.chip_timer[op] + 1
        @ops.chip_timer[op] = timer
        # One more than the noughts the timer ends in.
        length = 1
        while (timer & 1) == 0
          timer >>= 1
          length += 1
        end
        length = 0 if length > 12
        reached = high + length
        shift = 1 if reached == 12
        shift = (low >> 1) & 1 if reached == 13
        shift = low & 1 if reached == 14
      end
      shift
    end

    # OPL2::Operator#attack_shift_for_fast_rates.
    def attack_shift_for_fast_rates(high, low, place)
      shift = (high & 3) + @attack_shifts[(low * 4) + (place & 3)]
      shift = 3 if shift > 3
      shift = place & 1 if shift == 0
      shift
    end

    # One sample down toward +floor+ by +fall+; the caller asks whether the loss has got there
    # (OPL2::Operator#fallen_to?).
    def fall_toward(op, floor, fall)
      loss = @ops.loss[op]
      @ops.loss[op] = loss + fall if loss < floor
    end
  end
end
