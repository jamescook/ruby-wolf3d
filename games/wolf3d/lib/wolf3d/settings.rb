# frozen_string_literal: true

module Wolf3D
  # WHAT THE PLAYER HAS SET IN THE MENUS, kept in one object every part that reads it is handed.
  #
  # The SOUND row is the one setting: OFF, EFFECTS_ONLY or EFFECTS_AND_MUSIC (Music). The menus
  # change it, the sounds and the music play under it, and the high scores' record keeps it
  # between games. A number handed to a part is that part's own copy, as in Ruby, so a change the
  # menus made to theirs would never reach the music. Handed this object instead, every part reads
  # the one number through it.
  class Settings
    # Named for what it is, so a test and a profile read it as `sound_setting`.
    game_variables sound: :sound_setting

    attr_accessor :sound

    def initialize(sound:)
      @sound = sound
    end
  end
end
