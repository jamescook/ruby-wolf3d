# Wolfenstein 3D in Ruby

This is Wolfenstein 3D, the 1992 shooter by id Software, written again in Ruby. It has all six
episodes, from the first cell to the last boss. The rules come from the original's source code, so
the guards, the doors and the secret walls behave as you remember them.

It is built with [VBlank](https://github.com/vblank-rb/vblank), a framework for retro games in Ruby.
You write a game in Ruby, and VBlank turns it into a program for a computer or an old console.

**You need your own copy of Wolfenstein 3D.** The maps, the pictures and the sounds belong to their
owners, so they are not in this repository. The free shareware episode is enough to play.

## Where it runs

| | |
|---|---|
| Your computer | You can play it now, in a window. |
| DOS and PlayStation | These are the main targets. They do not build yet. |

The project started on the Game Boy Advance. For that reason, the window shows a picture of
240×160 for now. The original's picture is 320×200, and the DOS version uses that size.

## Play it

### 1. Get the game's files

Use one of these copies. Both must be version 1.4.

- **The six episodes**, which GOG sells. The files end in `.WL6`.
- **The shareware episode**, which is a free download. The files end in `.WL1`. The download is a DOS
  installer, so run it in [DOSBox](https://www.dosbox.com) to get the files.

Spear of Destiny does not work yet.

### 2. Install what the game needs

You need [Ruby](https://www.ruby-lang.org) 4.1. Then install the libraries:

```sh
brew install mgba sdl3                                       # on a Mac
sudo apt install build-essential libmgba-dev libsdl3-dev     # on Debian or Ubuntu
```

Then get this repository and its gems:

```sh
git clone https://github.com/jamescook/vblank-wolf3d.git
cd vblank-wolf3d
bundle install
```

### 3. Name the folder that holds your copy

```sh
cp games/wolf3d/wolf3d.example.yml games/wolf3d/wolf3d.yml
```

Open `games/wolf3d/wolf3d.yml`. On the `data:` line, write the folder that holds your files.

### 4. Start the game

```sh
bundle exec vblank run games/wolf3d/wolf3d.rb
```

The first start takes a few minutes, because it builds the game from your files. After that, the game
starts at once.

## Controls

| Key | What it does |
|---|---|
| Up, Down | Walk |
| Left, Right | Turn |
| A, S | Step left, step right |
| Z | Fire |
| X | Open a door, push a secret wall, pull the lift's lever. Hold it to run. |
| Backspace | Change weapon |
| Enter | Pause, and open the menu |
| F1 | Open the window's own menu: size, volume, fullscreen |
| Escape | Stop the game |

A gamepad works too.

## What is in the game

- All six episodes, with the secret floors
- Every enemy, from the brown guards to Hitler, and the death cam
- The four weapons, the treasure, the keys and the extra lives
- The four difficulty settings, from "Can I play, Daddy?" to "I am Death incarnate!"
- The original's music and sound effects
- Saved games, in seven slots
- The high scores, and the story at the end of each episode

Two things are not finished:

- The "Read This!" help screens are missing
- The face on the status bar shows your health, but it does not look around

## Work on the code

The game is in `games/wolf3d/`. Its code is in `lib/`, and its tests are in `test/`.

```sh
rake data_guard:install                          # once, before your first commit
rake test                                        # all the tests
rake test TEST=games/wolf3d/test/test_maps.rb    # one file
```

The first command makes git refuse a commit that holds any of the original's files. The tests need
both copies of the game, so put the shareware's folder on the `shareware:` line of `wolf3d.yml`.

To build less while you work, name a part of the game. This plays the first floor alone:

```sh
bundle exec vblank run games/wolf3d/wolf3d.rb --slice floor_one
```

`rake -T` lists the other tasks, and `bundle exec vblank help` lists the other ways to build.
