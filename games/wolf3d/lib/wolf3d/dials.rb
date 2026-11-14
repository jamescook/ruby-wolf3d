# frozen_string_literal: true

# THE DIALS on their own, with nothing else of the game: the Rakefile reads them to hand them to
# `vblank` and to refuse them in `rake shell:check`. That check loads wolf3d.rb itself to find the
# game it declares, so the Rakefile must not load the game first: a second load of a required file
# declares nothing.
module Wolf3D
  # THE DIALS, as the environment spells them and as the build is told them. A build is handed
  # its settings (`GAME.program(settings: { floors: 1 })`, `vblank build games/wolf3d/wolf3d.rb --set
  # floors=1`); the environment is read only where a cartridge is built from the command line —
  # wolf3d.rb's last line — so a test building one floor never changes what another build sees.
  DIALS = { episodes: "WOLF3D_EPISODES", from: "WOLF3D_FROM", floors: "WOLF3D_FLOORS",
            start: "WOLF3D_START", armed: "WOLF3D_ARMED", ammo: "WOLF3D_AMMO",
            screen: "WOLF3D_SCREEN", seed: "WOLF3D_SEED", music: "WOLF3D_MUSIC", hold: "WOLF3D_HOLD" }.freeze

  # The settings the environment asks for — only the dials it actually sets, so an unset one
  # takes the game's own default.
  def self.settings_from(env)
    DIALS.filter_map { |name, var| [name, env[var]] unless env[var].to_s.strip.empty? }.to_h
  end
end
