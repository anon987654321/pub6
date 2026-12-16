# frozen_string_literal: true

module Postpro
  # Read-only DNG camera profile decoder. No colour transform is implied.
  class DCP
    class Error < StandardError; end

    MAX_BYTES = 8 * 1024 * 1024
    MAX_TAGS = 128
    MAX_VALUES = 262_144
    TABLES = { hue_sat_1: [50938, 50937], hue_sat_2: [50939, 50937], look: [50982, 50981] }.freeze

    def self.read(path)
      File.open(path, "rb") { |file| new(file.read(MAX_BYTES + 1)) }
    end

    def initialize(bytes)
      raise Error, "invalid profile size" unless bytes.is_a?(String) && bytes.bytesize.between?(8, MAX_BYTES)
      @bytes = bytes.b.dup.freeze
      @little = case @bytes.byteslice(0, 2)
                when "II" then true
                when "MM" then false
                else raise Error, "invalid byte order"
                end
      raise Error, "invalid DCP magic" unless uint(2, 2) == 0x4352
      offset = uint(4, 4)
      raise Error, "invalid IFD offset" if offset < 8
      count = uint(offset, 2)
      raise Error, "too many tags" if count > MAX_TAGS
      slice(offset, 2 + count * 12 + 4)
      @tags = {}
      count.times do |index|
        entry = offset + 2 + index * 12
        tag = uint(entry, 2)
        raise Error, "duplicate tag #{tag}" if @tags.key?(tag)
        @tags[tag] = [uint(entry + 2, 2), uint(entry + 4, 4), entry + 8]
      end
      raise Error, "multiple IFDs unsupported" unless uint(offset + 2 + count * 12, 4).zero?
    end

    def tone_curve
      return unless @tags.key?(50940)
      values = floats(50940)
      raise Error, "invalid tone curve length" unless values.length >= 4 && values.length.even?
      points = values.each_slice(2).to_a
      unless values.all? { |value| value.between?(0.0, 1.0) } && points.each_cons(2).all? { |a, b| a[0] < b[0] }
        raise Error, "invalid tone curve domain"
      end
      points
    end

    def table(name)
      tag, dimension_tag = TABLES.fetch(name)
      return unless @tags.key?(tag)
      dimensions = payload(dimension_tag, 4, 4).unpack(@little ? "V*" : "N*")
      unless dimensions.length == 3 && dimensions.all?(&:positive?) && dimensions[1] >= 2
        raise Error, "invalid table dimensions"
      end
      values = floats(tag)
      unless dimensions.reduce(3, :*) == values.length && values.each_slice(3).all? { |_, s, v| s >= 0 && v >= 0 }
        raise Error, "invalid table shape or scale"
      end
      { dimensions:, values: }
    end

    private

    def slice(offset, length)
      raise Error, "profile bounds exceeded" unless offset >= 0 && length >= 0 && offset + length <= @bytes.bytesize
      @bytes.byteslice(offset, length)
    end

    def uint(offset, width)
      slice(offset, width).unpack1(width == 2 ? (@little ? "v" : "n") : (@little ? "V" : "N"))
    end

    def payload(tag, expected_type, width)
      type, count, field = @tags.fetch(tag) { raise Error, "missing tag #{tag}" }
      raise Error, "invalid tag #{tag}" unless type == expected_type && count.between?(1, MAX_VALUES)
      length = count * width
      slice(length <= 4 ? field : uint(field, 4), length)
    end

    def floats(tag)
      values = payload(tag, 11, 4).unpack(@little ? "e*" : "g*")
      raise Error, "nonfinite table #{tag}" unless values.all?(&:finite?)
      values
    end
  end
end
