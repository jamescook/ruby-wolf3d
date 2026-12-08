# frozen_string_literal: true

module Wolf3D
  # WHERE THE MENUS' PICTURES COME FROM: the title, the credits, the rating box, the plates over the
  # menus, the gun, the difficulty portraits (MenuArt's pictures, each declared as `menu_<name>`).
  #
  # A TRIMMED BUILD GIVES THEM AS COLOURS (Baked), read from VGAGRAPH and shortened while it is
  # built. A WHOLE BUILD TAKES THEM FROM ITS DATA PACK (Packed), as places in the game's 256 colours:
  # VgagraphUnpacking writes every named picture into vga_pictures and the two shortened screens into
  # screen_pictures. Menus and BigLettering ask for each picture here and never which kind of build
  # they are in.
  #
  # WHAT IT ANSWERS: declare(name, called:), the picture declared under +called+.
  module MenuPictures
    # THE PICTURES AS COLOURS, worked out from VGAGRAPH while building.
    class Baked
      def initialize(build, art, palette)
        @b = build
        @art = art
        @palette = palette
      end

      def declare(name, called: :"menu_#{name}")
        cut = @art.picture(name, @palette, rows: MenuArt.rows_on(@b))
        @b.image called, width: cut[:width], height: cut[:height], data: cut[:data]
      end
    end

    # THE PICTURES AS THE PACK HOLDS THEM, at the sizes MenuArt gives.
    class Packed
      def initialize(build, art, pack)
        @b = build
        @art = art
        @pack = pack
      end

      # The pack holds the title and the credits cut to the Advance's 160 rows (VgagraphUnpacking),
      # so a screen that shows more of them is refused rather than shown a cut picture.
      def declare(name, called: :"menu_#{name}")
        width, height = @art.size(name)
        if MenuArt::FULL_SCREEN.include?(name) && MenuArt.rows_on(@b) != height
          raise ArgumentError,
                "The data pack holds the #{name} picture #{height} rows tall. This screen shows " \
                "#{MenuArt.rows_on(@b)} rows of it. Build the game with its pictures baked in."
        end
        places = if MenuArt::FULL_SCREEN.include?(name)
                   @pack[:screen_pictures].pixels(VgagraphUnpacking::SCREEN_AT.fetch(name), width * height)
                 else
                   @pack[:vga_pictures].pixels(VgagraphUnpacking::PICTURE_AT.fetch(name), width * height)
                 end
        @b.image called, width: width, height: height, colors: Palette.game.colours, places: places
      end
    end
  end
end
