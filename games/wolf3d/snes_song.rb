# frozen_string_literal: true

# ONE OF THE GAME'S SONGS ON A SUPER NINTENDO CARTRIDGE OF ITS OWN, as notes on recorded instruments
# (Opl2Score), for hearing how the conversion sounds before the game itself builds for that console.
# It plays the song once from power-on. The setting `track` is the song's number in AUDIOT, the first
# floor's by default; it needs a copy of the game, as every song does.
#
#   ruby games/wolf3d/tools/snes_song.rb 3     # tmp/snes_song_3.wav, and what the song takes
#
# A build file of its own, beside wolf3d.rb, and not loaded with the game: a tool that builds "the
# game in the file" would otherwise find this one.

require_relative "lib/wolf3d"

module Wolf3D
  SNES_SONG = VBlank.game("WOLF3D SONG", consoles: %i[snes]) do
    track = setting :track, Music::GETTHEM
    converted = Opl2Score.new(Wolf3D.adlib_music.writes(Integer(track)))
    enable_sound
    names = converted.declare_instruments(self, :song)
    music = songs :music, [converted.score(names, plays_once: true)]
    game_loop { music.play 0 }
  end
end
