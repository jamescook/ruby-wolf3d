# frozen_string_literal: true

source "https://rubygems.org"

# The framework this game is built with. VBlank is pre-1.0 and moves with this game, so it is
# pinned to a commit rather than a release: a clone builds with the version the game was last
# tested on, and another commit in the checkout beside this one changes nothing here. To move the
# pin, edit VBLANK_PIN and run `bundle install`. WOLF3D_VBLANK points at a checkout as it stands
# instead, for trying a VBlank change before it is committed.
VBLANK_PIN = "cfa194f460a3f54541e4697018d5881baaeee599"

# The pin comes from the sibling checkout when there is one, so a commit there need not be pushed
# to be pinned; a clone with none beside it fetches the pin from GitHub.
sibling = File.expand_path("../vblank", __dir__)
vblank_source = File.directory?(File.join(sibling, ".git")) ? sibling : "https://github.com/vblank-rb/vblank.git"

local = ENV.fetch("WOLF3D_VBLANK", nil)
local = File.expand_path(local, __dir__) if local
local = nil unless File.directory?(local.to_s)

# THE EMULATORS are gems of their own and not dependencies of vblank: building a cartridge is
# pure Ruby, and only running one needs a C compiler and libmgba. This suite runs the built
# cartridge on a real console, so it needs the Game Boy Advance one. Bundler builds its C
# extension on install, per Ruby ABI, which is what makes changing Ruby version a rebuild rather
# than a library that will not load. It needs libmgba: brew install mgba, or apt install libmgba-dev.
#
# THE SUPER NINTENDO'S EMULATOR comes from the same repository, for the tests that hear the music
# a Super Nintendo cartridge plays. It is bsnes, built as a library the first time it is installed
# (it needs make, patch and a C++ compiler), and driven from Ruby with no extension of its own.
if local
  # A lock of its own, so that trying a checkout never rewrites the pin's lock: a run against the
  # pin that finds the checkout's lock refuses to start.
  lockfile "Gemfile.checkout.lock"
  # Bundler builds no extension for a path: source. Run `rake compile_emulator` in the checkout
  # once, and again after changing Ruby version.
  gem "vblank", path: local
  gem "ruby-gba-emulator", path: File.join(local, "ruby-gba-emulator")
  gem "ruby-snes-emulator", path: File.join(local, "ruby-snes-emulator")
else
  # ONE BLOCK FOR ALL THE GEMS, because they live in one repository.
  #
  # The obvious way to write this is a `gem` line for each naming the same github: and it is
  # wrong. Bundler counts `glob:` as part of a git source's identity, so lines with different
  # globs are separate sources; but the directory it clones into is named from the URL alone.
  # Several sources, one directory, and on a cold cache they race and the clone dies:
  #
  #   fatal: cannot copy '.../templates/info/exclude' to '.../info/exclude': File exists
  #   fatal: shallow file has changed since we read it
  #
  # A `git ... do ... end` block is one source holding every gem: one clone, one revision. The
  # glob has to match all the gemspecs: the framework's at the root, the emulators' a directory down.
  git vblank_source, ref: VBLANK_PIN,
      glob: "{,ruby-gba-emulator/,ruby-snes-emulator/}*.gemspec" do
    gem "vblank"
    gem "ruby-gba-emulator"
    gem "ruby-snes-emulator"
  end
end

gem "minitest", "~> 6.0"
gem "rake", "~> 13.0"

# Runs the suite on every core in one process, as Ractors — the framework's suite runs the
# same way. It is not on rubygems.org, so it comes from git.
gem "minitest-ractor", git: "https://github.com/jamescook/minitest-ractor.git", group: :test

# For `rake build:profile` alone, which samples a build of this game. It is this game's own
# tool and not the framework's: what it measures is the time between typing the command and
# holding a cartridge, which is Ruby running on your machine. How the finished cartridge spends
# its frames is a different question with a different instrument (rom.profile).
gem "stackprof", "~> 0.2", platforms: :ruby # Not Windows, which has none of the signals it samples by
