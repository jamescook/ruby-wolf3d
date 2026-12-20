# Wolfenstein 3D

Wolfenstein 3D, built with [VBlank](https://github.com/vblank-rb/vblank).

## You need your own copy of the game

None of Wolfenstein's data is freely licensed, so none of it is in this repository. You supply
it and the build is pointed at it.

The build needs one of two releases, both version 1.4. One is the registered six episodes: the
`*.WL6` files GOG sells. The other is the shareware episode: the `*.WL1` files, which are a free
download. The build checks the files first and stops if they are anything else. That includes
Spear of Destiny, the six episodes Apogee sold, and changed files.

The build reads the files you own. It never copies them into the repository, and the converted
output is ignored by git.

### A build with none of the game in it

A shell build holds none of Wolfenstein's files, so you can give it to somebody who owns the game.
They load their own copy into it once.

```sh
bundle exec vblank run games/wolf3d/wolf3d.rb --shell                                       # play it now
bundle exec vblank build games/wolf3d/wolf3d.rb --format=ruby --shell --output=wolf3d-shell.rb  # a file to give
```

1. Start the shell. It shows a menu with LOAD ROM and SETTINGS.
2. Pick LOAD ROM.
3. Pick the folder that holds your `*.WL6` or `*.WL1` files.
4. Wait while the bar fills. The shell reads the walls, the pictures, the sounds and the music.
   The music takes the longest.
5. The game starts.

The shell keeps what it read in a file of its own. The next start plays at once and does not ask
for your copy. If a new build of the shell must read the files again, the menu says so. Load your
copy again.

`rake shell:check` does all of these steps with no player. It also checks that the shell shows the
same pictures and plays the same sounds as a build made straight from your copy.

## Build it

```sh
bundle install      # once
```

The same game runs in several places. Pick one:

| Where it runs | Command | What you get |
|---|---|---|
| A window, from Ruby | `bundle exec vblank run games/wolf3d/wolf3d.rb` | the game starts right away and leaves no file behind |
| A browser, built on each reload | `bundle exec vblank preview games/wolf3d/wolf3d.rb` | an address to open in your browser. Press Ctrl-C to stop it |
| A desktop app | `rake build:desktop` | `wolf3d-desktop`, for this computer. Needs zig 0.17 |
| A desktop app for another computer | `rake build:desktop:windows`, `:linux` or `:linux_arm` | `wolf3d-windows-desktop.exe`, `wolf3d-linux-desktop` or `wolf3d-linux-arm-desktop` |
| A web page | `bundle exec vblank build games/wolf3d/wolf3d.rb --format=web --output=wolf3d.html` | one HTML file |
| One Ruby file | `bundle exec vblank build games/wolf3d/wolf3d.rb --format=ruby --output=wolf3d-play.rb` | a file to copy anywhere. Needs Ruby, the gem `fiddle` and SDL3 |
| Game Boy Advance | `rake build` or `ruby games/wolf3d/wolf3d.rb` | `games/wolf3d/wolf3d.gba` |

**Ruby, the desktop app and the web page play the game well.** The Game Boy Advance plays it, but
not as well: a first-person view costs more than a frame holds, so the game runs at about 30
frames a second, 20 on the busiest floors, and moves that much slower. Most of this README is
about that console, because it is the one with limits worth writing down.

The Linux builds have not been run on Linux. The buttons below are the console's; the desktop
app's `--help` says which keys they are.

## Where the build's time goes

```sh
rake build:profile   # samples a full build; writes games/wolf3d/tmp/build-<when>.json
```

Drop that JSON on [speedscope.app](https://speedscope.app), or open it locally with
`npx speedscope games/wolf3d/tmp/build-<when>.json`. The run prints the heaviest routines too, so a reading
says something without a browser.

This measures the BUILD — Ruby, on your machine, turning your copy of the game into a
cartridge. Where the finished cartridge spends its frames is a different question with a
different instrument: `rom.profile`, which the framework provides.

The run says how long reading your copy of the game and declaring the cartridge took, before
the sampling starts, so a reading always shows how much of the time it is not looking at.

## Test it

```sh
rake test                           # the suite, on half the cores
rake test TEST=games/wolf3d/test/test_maps.rb    # one file
rake data_guard:install             # once per clone, before your first commit
```

The last one makes git refuse a commit that holds any of Wolfenstein's own files, or anything
made from them.

The game is in `games/wolf3d/`: its code, its tests, its tools and its films. The repository's
own `lib/` holds only what knows nothing about Wolfenstein, the compressions every id Software
game of the time keeps its data in, and `test/` tests that.

The framework's own suite does not run this one and knows nothing about it. That is
deliberate in both directions: much of what this checks needs game data nobody can
redistribute, so it would fail on every machine but yours — and a library should not have to
know the names of the games built on it. The suite needs your copy, the shareware copy and the
emulator. If one of them is missing, the suite stops before any test runs and names it.

## What works so far

The real game, read from your own copy of the data: the first-person view, walls textured from VSWAP, doors that slide open and shut, pushwalls, all
five kinds of enemy — guard, officer, SS, dog and mutant — that patrol, hear and see you, close
in, and shoot or bite, and can be shot and killed, the things and pickups standing in the rooms,
all four weapons drawn in your hands and shown on the status bar, and the game's sound effects
through the sampled mixer. Without your own copy of the data the game still builds; it shows a
title screen and says so instead of a floor.

## How you play it

| Button | What it does |
|---|---|
| Up / Down | walk forward and back |
| Left / Right | turn |
| A | open a door, shove a secret wall, pull the lift's lever; hold to run |
| B | fire what is in your hands |
| L / R | step sideways, and you can turn at the same time |
| SELECT | change weapon, through the ones you are carrying |
| START | pause, which is the main menu with two rows turned over |

**Four weapons, and one button to walk between them.** You start with a knife and a pistol; a
machine gun and a chain gun lie on the floors of the game and each hands you six rounds as well
as itself. The list wraps at both ends, and with nothing left to fire you cannot change at all —
an empty player is stuck with the knife until they find a clip, and the moment they do, the gun
they chose comes back on its own.

All four run the same four frames when you fire, six passes each: raise, fire, follow through,
lower. So a pistol is one press one round however hard you tap, and the way to shoot faster is a
better gun — the machine gun repeats while you hold the button and the chain gun does it twice as
fast. What a shot takes off a man is decided by how far away he is and not by what fired it, so a
chain gun is not a harder-hitting pistol, it is more pistol shots. The knife is the exception,
and it is a reach: about a cell and a half, and past that the swing meets nothing.

Whole episodes: ten floors each, and the lift at the end of one takes you to the next. Step into
the car, face the lever, and pull it. On floor one the lift is behind the elevator door at the
north end of the map, and there is a second, secret one that takes you to the hidden floor.

## How much of the game the cartridge holds

All six episodes, by default. Build a part of it when you are building over and over, with a slice:

```sh
vblank slices games/wolf3d/wolf3d.rb                         # the parts there are
vblank build games/wolf3d/wolf3d.rb --slice episode_one      # just the first episode
vblank run games/wolf3d/wolf3d.rb --slice floor_one          # its first floor, the fastest build there is
vblank run games/wolf3d/wolf3d.rb --slice boss_floor         # three cells from Hans Grosse, with the chain gun
```

The slices are `floor_one`, `episode_one`, `two_episodes` and `boss_floor`. A slice is for working on
the game, not for playing it: its cartridge stops where its floors end. They are the only way to build
part of the game, and the environment is not read for it.

**Nothing about it reaches the frame rate** — it is ROM and build time and nothing else. Each
floor adds its map, its blocking, its doors, its walls that move, its guards and everything lying
on it, and none of that is work the game does while you play. Measured on the registered
release:

| | ROM | build |
|---|---|---|
| all six episodes | 16MB | about half a minute |
| one episode | 8MB | about a quarter of a minute |

A slice is a set of the game's own settings, and `--set` moves it: `episodes`, `from`, `floors`, `start`,
`armed`, `ammo` and `screen`. A cartridge boots on the first floor it holds, and the only way to read
what a *later* floor costs is to build one that starts there:

```sh
bundle exec vblank profile games/wolf3d/wolf3d.rb --set episodes=1 --set from=1 --set floors=1
```

Floors differ enormously in what stands on them — the second floor of episode one carries three
times the guards and three times the scenery of the first — so "what does a frame cost" has no
single answer for the game, only one per floor.

The art in VGAGRAPH is read now — the status bar's steel plate, the numerals it counts in, the
twenty-four faces that watch you, the four guns, the title screen, and both of Wolfenstein's
proportional alphabets. The bar and the menus draw with it; the bar's own labels are cut out of
the plate.

### The bar does not have room for everything the original's has

Wolfenstein's bar carries eight fields across 320 columns; this screen is 240. The pictures and
figures alone come to 192 of those, and the five words above them add 46 more — 238, with two
columns left to divide between nine separations. It does not fit, and no amount of shrinking
makes it: a groove between two fields is two columns wide and has to start on an even one, so a
gap of four is already too narrow to keep clear of the lettering on both sides, and even a gun
drawn half size leaves gaps of two.

So one field goes, and it is **the floor number** — 26 columns for a number that is set when a
floor starts and never moves again, where everything else on the bar answers to what the player
is doing. The weapon takes its place, at the far right where the original puts it, drawn at 36
columns of its 48. That is not a taste either: three quarters is the reduction the whole screen
is already under, 240 of 320. What it costs is detail rather than the point of the field — two
of every three columns and rows are kept, and the four guns stay as far apart from each other as
they were, between a quarter and a half of any pair's pixels differing at either size. The seven
fields and the six gaps then come to exactly 240.

## The menus

The cartridge boots the way the game does: the rating box, then a loop of still screens — the
title, the credits, round again — that any button breaks out of into the menu. There is no
"press start" anywhere in Wolfenstein, and there is none here.

| Screen | How you reach it |
|---|---|
| The rating box | at boot |
| The title screen | wait 5 seconds, or `--set screen=title` |
| The credits | wait 20 seconds, or `--set screen=credits` |
| The main menu | any button, from any of those |
| The episode list | NEW GAME — on a cartridge holding more than one episode |
| The difficulty screen | NEW GAME, then an episode |
| The game | pick a difficulty |
| The pause menu | START, while playing — it is the main menu with two rows turned over |

Two of those are slow to reach, so the cartridge can be told to boot on any of them. It is a
measuring dial, not a way to play:

```sh
vblank run games/wolf3d/wolf3d.rb --set screen=credits
```

The names are `notice`, `title`, `credits`, `menu`, `episodes`, `difficulty`, `playing`, `load`, `scores` and `won`.
Asking for `episodes` on a cartridge holding one is a build error that says so.

**The title and the credits drift.** Both were painted 320×200 for a screen this console does
not have. Squeezing them to 240 is what ruins the credits — its writing spans 305 of its 320
columns, so 65 columns come out of the words themselves, and every stroke there is two pixels
wide. So nothing is squeezed across: every column is kept and the *window* walks over the
eighty that do not fit, out and back, over about four fifths of the time the screen is up. Down
the screen there is nothing to lose — 72 of the credits' 200 rows are empty and only 40 need to
go — so the emptiest are taken and the writing is untouched. It moves two pixels at a time
because the double-buffered screen holds two pixels in each of its places and will not take one.

**The episode list shows what the cartridge holds.** A default build has all six, so all of them
are pickable; a slice of fewer episodes shows the rest greyed out. A cartridge
holding only one episode does not ask at all — a list with one pickable row is a question with
one answer — so NEW GAME goes straight to the difficulty screen.

What the menu offers, and what it does not: NEW GAME (END GAME once a game is on), LOAD GAME,
SAVE GAME greyed until a game is on, SOUND on or off, VIEW SCORES, and BACK TO DEMO (BACK TO GAME
from a pause). The original's Read This! and Control screens are not offered — the first has nothing
to show yet and the second calibrates a mouse and a joystick.

**Winning an episode** goes as it does in the original: BJ runs out of the castle and jumps, then a
screen gives your time and averages over the episode, then the story of what happens next, then
the table.

**The high score table** holds seven games and survives the power going off. It follows the credits
in the attract loop, and a game that earns a row asks for a name: up and down change the letter,
left and right change which one, and A finishes.

**A save is the whole game at that moment**, every guard and door, and nothing is saved unless you
ask, as in the original. There are seven slots where the original has ten, because that is all the
largest save memory a cartridge can have will hold. Each slot says its episode and floor, since a
console has no keyboard to type a name on, and F8 and F9's quick save has no spare button to live on.

**How tough you say you are changes the game.** Wolfenstein's four settings decide two things and
this does both. They decide **which enemies are there**: plane 1 holds each kind's eight spawn codes
three times over, once for every game, once from the middle setting up and once for the hardest,
so the first floor stands up ten men on "Can I play, Daddy?" and thirty-two on "I am Death
incarnate!". And they decide **what a shot takes off you** — a quarter of it on the easiest
setting, which is the easiest setting alone: "Don't hurt me." hurts you as much as the hardest
does, and the two easiest bring in exactly the same men. (They also toughen a mutant, and only a
mutant: 45 hit points on the easiest and 65 on the hardest, where everything else is flat.)

The cartridge carries every setting's enemies, because the screen that asks is a long way after
the build. Carrying them costs a frame nothing — one its setting leaves out is never spawned, so
it takes no slot, is never drawn and never thinks. Standing them up costs what you would expect
and it is worth knowing before you pick: on the busiest floor of the first episode the easiest
setting runs at 30 frames a second, the middle one at 29, and the hardest at 20.

**Five kinds of enemy walk the floors**, which is every kind Wolfenstein has short of its
bosses: the brown guard, the officer, the SS, the dog and the mutant. Each is the same shape of
thing — a place, a facing, eight poses, a state table and a mind — with different numbers in it,
and the numbers are what you feel:

| | takes | runs at | fires | leaves | worth |
|---|---|---|---|---|---|
| guard | 25 | 3× its walk | 3 pictures, one shot | half a clip | 100 |
| dog | 1 | 2× its walk, and it walks fast | nothing — it jumps and bites | nothing | 200 |
| officer | 50 | **5×** its walk | 3 pictures, gun up in a third of the time | half a clip | 400 |
| SS | 100 | 4× its walk | 9 pictures, **four** shots a burst | **a machine gun** | 500 |
| mutant | 45–65 | 3× its walk | 4 pictures, two shots, the first before the arm is up | half a clip | 700 |

**The SS is where the machine gun comes from**, which is most of how a player ever gets their
second weapon: the original hands you one off a dead SS when you have not got one, and half a
clip when you have. A dog is the odd one — no gun at all, so it has to reach you, and a barrel
in a corridor stops it dead where a guard shoots over the top. And the mutant is the one kind a
harder game toughens: everyone else holds the same hit points on all four settings.

**FIVE KINDS COST WHAT ONE COSTS.** A state number already says which kind is in it, so every
number a kind decides — its picture, its speed, how it attacks, how it falls, what it leaves —
is a column of a read-only table looked up by that one number. Nothing in the pool remembers a
kind and nothing branches on one. Measured on the same floor with the same ten men on it before
and after, a frame went from 421.3 scanlines to 423.0. What a floor really costs is how many
enemies stand on it, which is the game rather than the machinery.

**The bosses stand on their floors**: Hans and Gretel with their chainguns, Schabbs with his
syringes, Giftmacher and Fettgesicht with their rockets, the fake Hitlers with their fire, and the
machine with the man inside it.

**Killing Schabbs, Giftmacher, Fettgesicht or Hitler ends the episode**, by way of the death cam:
"Let's see that again!", and he falls a second time in front of you. Hans and Gretel leave the gold
key to the way out instead.

Not yet there: the AdLib music and the effects Wolfenstein never recorded to raw PCM.

**All six episodes fit on one cartridge**, which is sixty floors and 16MB. It nearly did not: five
kinds of enemy took the pool the floor's enemies stand in from 78 slots to 145, and a list used to
round its capacity up to the next power of two — so 145 became 256, and the slots nobody planned
for came out of the console's 32K of quick memory. A list is allocated at the size it asks for now (see the framework's `list`), which gave
back 8.5K, and the routine that draws the view is three routines rather than one, so the
placement chooser can keep the parts that fit rather than turning the whole thing down.
