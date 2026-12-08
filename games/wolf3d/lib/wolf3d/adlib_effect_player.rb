# frozen_string_literal: true

module Wolf3D
  # The AdLib card's chip, the Yamaha YM3812, as VBlank models it: OPL2 is one channel's operators and
  # their tables, OPL2Track all nine channels played from a log of writes. The effects, the music and
  # their game-code copies that run at LOAD ROM all read these.
  OPL2 = VBlank::Audio::OPL2
  OPL2Track = VBlank::Audio::OPL2Track

  # Wolfenstein's AdLib sound-effect driver: one channel of the chip, played the way the original
  # plays an effect, turning an effect from AdlibSounds into samples. The chip itself is VBlank's
  # (OPL2, its Operator); what is here is only how the game drives it.
  #
  # ### How the original drives the chip for an effect
  #
  # id_sd.cpp, SDL_ALPlaySound and SDL_ALService. One channel; the instrument's registers once;
  # feedback nought whatever the instrument names; and then every 1/140 of a second a byte: the low
  # part of the pitch, with the key held down, or nought to let go. The high part of the pitch never
  # changes, so the block is the octave of the whole effect.
  #
  # So none of the chip's music-only parts is reached: no rhythm mode, no feedback or additive
  # connection, and no vibrato, which moves a pitch by its top three bits, and an effect's pitch is
  # one byte, so they are always nought.
  #
  # ### Written twice
  #
  # This is plain Ruby, and plays an effect while a trimmed build is made. AdlibUnpacking is the same
  # arithmetic as game code, which a whole build runs on the player's machine at LOAD ROM.
  # test_floor_unpacking holds the two to each other for every effect of both releases.
  class AdlibEffectPlayer
    # A seventh of the chip's own rate, which is about the rate of the recordings in VSWAP. Each
    # sample written is seven of the chip's, averaged, which keeps out the high notes that would
    # fold back down as noise.
    RATE_DIVIDER = 7
    RENDER_RATE = OPL2::NATIVE_RATE / RATE_DIVIDER

    # id_sd.cpp: the effects are serviced 140 times a second.
    TICKS_PER_SECOND = 140
    NATIVE_SAMPLES_PER_TICK = OPL2::NATIVE_RATE / TICKS_PER_SECOND

    # A note ends and its release may still be sounding. Half a second is more than any effect's.
    TAIL_SAMPLES = OPL2::NATIVE_RATE / 2

    # Seven samples at full wave, which a written sample is a share of, out of FULL_SAMPLE.
    FULL_SUM = RATE_DIVIDER * OPL2::FULL_WAVE
    FULL_SAMPLE = 127

    # Effect to samples: signed bytes at RENDER_RATE, ending when the sound does.
    def self.render(effect) = new(effect).render

    def initialize(effect)
      @block = effect.block & 7
      @notes = effect.notes
      @modulator = operator_of(effect.instrument.modulator)
      @carrier = operator_of(effect.instrument.carrier)
      @clock = 0
      @sum = 0
      @tremor = 0
      @out = []
    end

    def render
      @notes.each do |note|
        key_note(note)
        NATIVE_SAMPLES_PER_TICK.times { play_sample }
      end
      key_off_both
      TAIL_SAMPLES.times do
        break if @carrier.quiet?

        play_sample
      end
      @out.pop while @out.last&.zero?
      @out
    end

    private

    # The instrument's five registers (AdlibSounds::Operator), at the effect's block, every rate
    # settled by it alone: a pitch of one byte never reaches the bit of fnum that would move them.
    def operator_of(registers)
      operator = OPL2::Operator.new(OPL2::NATIVE_CLOCK)
      operator.char = registers.char
      operator.scale = registers.scale
      operator.attack = registers.attack
      operator.sustain = registers.sustain
      operator.wave = registers.wave
      operator.tune(@block, 0)
      operator
    end

    # The chip's tremolo at the shallow setting, which the driver leaves its register at, read once
    # a tick; then the tick's note, or a rest.
    def key_note(note)
      count = (@clock / OPL2::TREMOLO_SAMPLES) % (2 * OPL2::TREMOLO_PEAK)
      @tremor = (count < OPL2::TREMOLO_PEAK ? count : (2 * OPL2::TREMOLO_PEAK) - count) >> OPL2::TREMOLO_SHIFT
      return key_off_both if note.zero?

      [@modulator, @carrier].each do |operator|
        operator.tune(@block, note)
        operator.key_on
      end
    end

    def key_off_both
      @modulator.key_off
      @carrier.key_off
    end

    def play_sample
      bend = @modulator.stage == OPL2::OFF ? 0 : @modulator.step(0, @tremor)
      @sum += @carrier.stage == OPL2::OFF ? 0 : @carrier.step(bend, @tremor)
      @clock += 1
      return unless (@clock % RATE_DIVIDER).zero?

      @out << sample_of(@sum)
      @sum = 0
    end

    # The seven samples' average out of FULL_SAMPLE, to the nearest. The sum is lifted above
    # nought before it is divided, since game code and Ruby divide a number below nought
    # differently.
    def sample_of(sum) = ((((sum + FULL_SUM) * FULL_SAMPLE) + (FULL_SUM / 2)) / FULL_SUM) - FULL_SAMPLE
  end
end
