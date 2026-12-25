# frozen_string_literal: true

# Test-only PNG writer: encodes 8-bit RGB (and greyscale+alpha) with filter 0
# or 2 applied for real, so the observation decoder exercises genuine
# reconstruction. Filter 2 subtracts the previous raw scanline; row 0 uses
# zeros. Not a fixture law target: it lives beside the tests that use it.

require "zlib"

module Studio
  module Lora
    module TestPng
      CHANNELS = { 2 => 3, 4 => 2, 6 => 4, 0 => 1 }.freeze

      module_function

      def write(path, width, height, pixels, colour_type: 2, filter: 0)
        channels = CHANNELS.fetch(colour_type)
        raise ArgumentError, "row width mismatch" unless pixels.all? { |row| row.size == width * channels }
        raise ArgumentError, "unsupported test filter" unless [0, 2].include?(filter)

        ihdr = [width, height, 8, colour_type, 0, 0, 0].pack("NNCCCCC")
        raw = +""
        previous = Array.new(width * channels, 0)
        pixels.each do |row|
          line = row.dup
          if filter == 2
            line = row.each_index.map { |i| (row[i] - previous[i]) & 0xFF }
          end
          previous = row
          raw << filter.chr << line.pack("C*")
        end
        idat = Zlib::Deflate.deflate(raw)
        File.binwrite(path, signature + chunk("IHDR", ihdr) + chunk("IDAT", idat) + chunk("IEND", ""))
        path
      end

      def signature
        "\x89PNG\r\n\x1a\n".b
      end

      def chunk(type, data)
        [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
      end
    end
  end
end
