# frozen_string_literal: true

require_relative "test_helper"

# A track read as notes rather than played through the chip: what the Super Nintendo's music is made
# from. The made-up release's track (Fixture::Release::MUSIC_WRITES) is small enough to read by hand.
# On channel nought a note is struck at tick 0 (register 0xB0 = 0x32: key on, block 4, the pitch's top
# bits 2, with 0xA0 = 0x58 below them), its carrier's level goes from 0 to 0x10 at tick 350, its pitch
# to 0x280 at tick 490, and it is let go at tick 910. Channel one strikes at tick 630 (0xB1 = 0x2D:
# block 3, pitch 0x130) at carrier level 8, and lets go at 1120.
class TestOpl2Score < Minitest::Test
  include Wolf3DTest

  WRITES = Wolf3D::Fixture::Release::MUSIC_WRITES

  def score = Wolf3D::Opl2Score.new(WRITES)

  # The chip's data sheet: a pitch number +fnum+ in octave +block+ sounds at fnum * 49716 / 2^(20 - block).
  def hertz(fnum, block) = fnum * 49_716 * (2.0**(block - 20))

  def test_a_note_lasts_from_its_key_going_down_to_its_key_coming_up
    notes = score.notes

    assert_equal [[0, 0, 910], [1, 630, 490]], notes.map { |note| [note.channel, note.at, note.length] }
  end

  def test_a_note_sounds_at_the_pitch_its_registers_name
    first, second = score.notes

    assert_in_delta hertz(0x258, 4), first.hz, 0.01
    assert_in_delta hertz(0x130, 3), second.hz, 0.01
  end

  # The carrier's level is how far below full the chip plays it, three quarters of a decibel a step:
  # nought is full, which is fifteen; eight is six decibels down, about half.
  def test_a_note_is_as_loud_as_its_carriers_level_says
    first, second = score.notes

    assert_equal 15, first.volume
    assert_equal 8, second.volume
  end

  # A NEAR-MISS the bead names: neither a new level nor a new pitch on a sounding note strikes it
  # again. Both carry it on from where it has got to.
  def test_a_level_or_pitch_changed_while_a_note_sounds_carries_it_on
    first = score.notes.first

    level, pitch = first.changes

    assert_equal [350, 4], [level.at, level.volume], "six decibels and more down: four of fifteen"
    assert_equal 490, pitch.at
    assert_in_delta hertz(0x280, 4), pitch.hz, 0.01
  end

  def test_each_channels_operators_are_one_instrument
    assert_equal 2, score.instruments.length
    assert_equal [0, 1], score.notes.map(&:instrument)
  end
end

# THE SAME TRACK ON THE SUPER NINTENDO, in a class of its own that does not include Wolf3DTest, so it
# runs in the main Ractor rather than in the pool: VBlank's sound processor encoder keeps a table a
# worker may not read (VBlank gba-kqcge), and building a Super Nintendo cartridge with a song stops
# there. When that is mended this goes back beside the tests above.
class TestOpl2ScoreOnSuperNintendo < Minitest::Test
  WRITES = Wolf3D::Fixture::Release::MUSIC_WRITES

  # The track played on a Super Nintendo cartridge of its own, each instrument a short recording of
  # one held note made through the chip, and the notes a song. The two notes sound from tick 0 to
  # 1120, which is 96 frames at 700 ticks a second, from the frame the song is first heard: the
  # cartridge spends its first frames sending the instruments to the sound chip.
  SNES_FRAMES = 200
  STARTS_BY = 40
  NOTES_FRAMES = 96
  # A let-go note fades (Opl2Score::RELEASE_SECONDS), and the chip's own echo of the sound player's
  # frames comes after; a few frames for both.
  FADED_BY = 12

  def super_nintendo_cartridge
    converted = Wolf3D::Opl2Score.new(WRITES)
    game = VBlank.game("OPL2 SCORE", consoles: %i[snes]) do
      enable_sound
      names = converted.declare_instruments(self, :opl2_test)
      music = songs :music, [converted.score(names, plays_once: true)]
      game_loop { music.play 0 }
    end
    game.build_rom(out: StringIO.new, err: StringIO.new, console: :snes)
  end

  def test_the_track_is_heard_on_a_super_nintendo_while_its_notes_sound
    loudest = VBlank::Diagnostics::Verifier.new(super_nintendo_cartridge, frames: SNES_FRAMES).loudest_by_frame

    by_ten = loudest.each_slice(10).map(&:max)
    first = loudest.index(&:positive?)

    refute_nil first, "heard at all; loudest each ten frames #{by_ten}"
    assert_operator first, :<, STARTS_BY, "heard once the instruments are in; #{by_ten}"
    assert (first...first + NOTES_FRAMES).all? { |frame| loudest[frame].positive? },
           "heard all the time a note sounds; #{by_ten}"
    assert (first + NOTES_FRAMES + FADED_BY...SNES_FRAMES).all? { |frame| loudest[frame].zero? },
           "and quiet once both have been let go; #{by_ten}"
  end
end
