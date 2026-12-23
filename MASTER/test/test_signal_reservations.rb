# frozen_string_literal: true

require_relative "helper"
require "yaml"

# Saffron and red are reserved hues (data/tokens.yml signal_reservations):
# saffron only for active operational signals, red only for failures and the
# live microphone. The floor reads the token authority itself, because a hue
# that quietly picks up a third meaning is how the reservation dies.
class TestSignalReservations < Minitest::Test
  HEX = /\A#[0-9a-fA-F]{6}\z/
  SAFFRON = { h: (25..55), label: "saffron" }.freeze
  RED = { h: [(-20...20), (340...360)], label: "red" }.freeze

  def test_the_reservations_declare_both_hues_through_their_roles
    tokens = load_tokens
    reservations = tokens.fetch("signal_reservations")
    assert_equal tokens.dig("shared_chrome", "color_active"), reservations.fetch("saffron"),
                 "saffron must be the color_active role components consume"
    assert_equal tokens.dig("shared_chrome", "color_danger"), reservations.fetch("red"),
                 "red must be the color_danger role components consume"
    assert_match(/active operational signals/, rule_text)
    assert_match(/failures and active microphone transmission/, rule_text)
  end

  def test_active_state_tokens_draw_saffron_never_red
    active = colored_tokens.select do |(_section, name), _hex|
      name.match?(/spinner|active|progress|meter|load|running|busy|live/i)
    end
    refute_empty active, "the sweep must see at least the declared active tokens"
    active.each do |(section, name), hex|
      family = hue_family(hex)
      refute_equal :red, family, "#{section}.#{name} carries a red hue (#{hex}); red is reserved for failures and the live microphone"
      assert_equal :saffron, family, "#{section}.#{name} (#{hex}) is an active signal and must draw saffron" if name.match?(/spinner/)
    end
  end

  def test_failure_tokens_do_not_draw_saffron
    failures = colored_tokens.select do |(_section, name), _hex|
      name.match?(/danger|error|fail/i)
    end
    refute_empty failures, "the sweep must see at least the declared failure tokens"
    failures.each do |(section, name), hex|
      refute_equal :saffron, hue_family(hex),
                   "#{section}.#{name} carries a saffron hue (#{hex}); saffron is reserved for active signals"
    end
  end

  private

  def load_tokens
    YAML.safe_load_file(File.expand_path("../data/tokens.yml", __dir__), aliases: true).fetch("tokens")
  end

  def rule_text
    load_tokens.fetch("signal_reservations").fetch("rule")
  end

  # Every leaf scalar that is itself a 6-digit hex, named by its token path:
  # [["face_root", "spinner_tint"], "#e39025"].
  def colored_tokens(node = load_tokens, path = [], found = [])
    case node
    when Hash
      node.each { |key, value| colored_tokens(value, path + [key.to_s], found) }
    when Array
      node.each { |value| colored_tokens(value, path, found) }
    when String
      if HEX.match?(node)
        section = path.length > 1 ? path[-2] : "tokens"
        found << [[section, path.last], node]
      end
    end
    found
  end

  def hue(hex)
    r, g, b = hex.delete("#").scan(/../).map { |pair| pair.to_i(16) }
    max = [r, g, b].max
    min = [r, g, b].min
    delta = max - min
    return 0 if delta.zero?

    hue = if max == r
            60 * (((g - b) / delta.to_f) % 6)
          elsif max == g
            60 * (((b - r) / delta.to_f) + 2)
          else
            60 * (((r - g) / delta.to_f) + 4)
          end
    hue.negative? ? hue + 360 : hue
  end

  def hue_family(hex)
    degrees = hue(hex)
    return :neutral if hueless?(hex)
    return :red if RED[:h].any? { |range| range.cover?(degrees) }
    return :saffron if SAFFRON[:h].cover?(degrees)

    :other
  end

  # A greyscale token carries no hue at all: the reservation governs hues,
  # and COLOUR already forbids state carried by colour alone.
  def hueless?(hex)
    r, g, b = hex.delete("#").scan(/../).map { |pair| pair.to_i(16) }
    [r, g, b].max - [r, g, b].min < 24
  end
end
