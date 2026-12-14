# frozen_string_literal: true

# HOW ONE OF THE GAME'S SONGS SOUNDS AS NOTES ON A SUPER NINTENDO, and what it takes there.
#
#   ruby games/wolf3d/tools/snes_song.rb [TRACK]
#
# TRACK is the song's number in AUDIOT (Music's constants; the first floor's, 3, by default). It
# builds Wolf3D::SNES_SONG for that track, plays it in the Super Nintendo emulator for as long as the
# song lasts and writes what it heard to tmp/snes_song_TRACK.wav under the game's folder, beside the
# Advance's recording of the same song (tmp/advance_song_TRACK.wav), which is rendered through the
# chip at the rate the Advance plays it. Then it says how many notes and instruments the song is and
# how many bytes the instruments take in the Super Nintendo sound chip's own format (nine bytes for
# every sixteen samples). Writes the game's own music to files, so they stay under tmp/ and out of git.
require_relative "../snes_song"
require "vblank/diagnostics"
require "fileutils"

track = Integer(ARGV.fetch(0, Wolf3D::Music::GETTHEM))
writes = Wolf3D.adlib_music.writes(track)
abort "This copy of the game holds no track #{track}." if writes.empty?

converted = Wolf3D::Opl2Score.new(writes)
seconds = writes.sum(&:last) / Wolf3D::AdlibMusic::TICKS_PER_SECOND.to_f
frames = (seconds * 60).ceil + 120

recordings = converted.instruments.map { |instrument| Wolf3D::Opl2Score.recording_of(instrument) }
brr_bytes = recordings.sum { |recording| (recording.pcm.length + 15) / 16 * 9 }
changes = converted.notes.sum { |note| note.changes.length }
channels = converted.notes.map(&:channel).uniq.length

puts format("track %d: %.1f s, %d notes and %d changes on %d channels, %d instruments", track, seconds,
            converted.notes.length, changes, channels, recordings.length)
puts "the instruments in the sound chip's format: #{brr_bytes} bytes (#{(brr_bytes / 1024.0).round(1)} KB)"
recordings.each_with_index do |recording, number|
  puts format("  instrument %d: %d samples, %s", number, recording.pcm.length,
              recording.holds_from ? "held from sample #{recording.holds_from}" : "dies away")
end

out = File.join(Wolf3D.home, "tmp")
FileUtils.mkdir_p(out)
program = Wolf3D::SNES_SONG.program(settings: { track: track }, console: :snes)
heard = VBlank::Diagnostics::SoundRecording.of(program, on: :cartridge, frames: frames)
snes_wav = File.join(out, "snes_song_#{track}.wav")
heard.write_wav(snes_wav)

rate = Wolf3D::AdlibMusic::CONSOLE_SAMPLE_RATE
advance = Wolf3D.adlib_music.recording(track, rate: rate).unpack("c*")
advance_wav = File.join(out, "advance_song_#{track}.wav")
VBlank::Diagnostics::SoundRecording.new(samples: advance.map { |sample| sample * 256 }, rate: rate,
                                        frame_seconds: Rational(1, 60)).write_wav(advance_wav)

puts "the Advance's recording: #{advance.length} bytes (#{(advance.length / 1024.0 / 1024).round(2)} MB)"
puts "heard on the Super Nintendo: #{snes_wav}"
puts "the Advance's recording:     #{advance_wav}"
