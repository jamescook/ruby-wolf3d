# frozen_string_literal: true

require_relative "test_helper"

# THE PARTS OF THE GAME A BUILD CAN BE MADE OF, named in `slices:` where the game is declared, and
# the only way to build part of the game: `vblank build games/wolf3d/wolf3d.rb --slice floor_one`.
# A slice is a set of the game's own settings, so what each one holds is read here through the
# functions that read those settings, and a slice that named a setting the game does not read, or a
# value it cannot read, fails here and not in the first build that asks for it.
class TestWolf3DSlices < Minitest::Test
  include Wolf3DTest

  SLICES = Wolf3D::GAME.slices

  # THE FLOORS A SLICE'S SETTINGS PICK, the way the game's setup picks them.
  private def floors_of(name)
    settings = SLICES.fetch(name).settings
    Wolf3D.pick_floors(episodes: settings[:episodes], from: settings.fetch(:from, 0), floors: settings[:floors])
  end

  def test_the_game_names_its_slices
    assert_equal %i[floor_one episode_one two_episodes boss_floor], SLICES.keys
  end

  def test_floor_one_is_the_first_floor_of_the_first_episode
    real_copy

    assert_equal [0], floors_of(:floor_one)
  end

  def test_episode_one_is_the_first_episodes_ten_floors
    real_copy

    assert_equal (0..9).to_a, floors_of(:episode_one)
  end

  def test_two_episodes_are_the_first_twenty_floors
    real_copy

    assert_equal (0..19).to_a, floors_of(:two_episodes)
  end

  # THE BOSS OF THE FIRST EPISODE, standing three cells from the player with the best gun: the
  # floor, the start, the weapon and its ammunition are each read as the game reads them.
  def test_the_boss_floor_is_the_first_episodes_last_floor_with_the_player_beside_the_boss
    real_copy
    settings = SLICES.fetch(:boss_floor).settings

    assert_equal [8], floors_of(:boss_floor), "the boss floor is the ninth of its episode"
    assert_equal [34, 17, :north], Wolf3D.where_to_start(settings.fetch(:start))
    assert_equal Wolf3D::Weapons::CHAIN_GUN, Wolf3D.armed_with(settings.fetch(:armed))
    assert_equal 99, Wolf3D.starting_ammo(settings.fetch(:ammo))
  end

  # A slice holds only the settings that pick part of the game: what the player sees first, the
  # seed and how the build holds its floors are the build's own to choose, on top of any slice.
  def test_a_slice_picks_floors_and_where_play_starts_and_nothing_else
    picking = %i[episodes from floors start armed ammo]

    SLICES.each do |name, slice|
      assert_empty slice.settings.keys - picking, "the slice #{name} sets something that is not a part of the game"
    end
  end

  # NOTHING BUT A SLICE BUILDS PART OF THE GAME: the environment is not read for how much of it to
  # build, and the game has no list of dials for it to be read through.
  def test_the_game_has_no_environment_dials
    refute Wolf3D.const_defined?(:DIALS), "a build is told what part of the game to hold by --slice"
    refute_respond_to Wolf3D, :settings_from
  end
end
