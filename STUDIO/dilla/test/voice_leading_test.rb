# frozen_string_literal: true

require "json"
require "minitest/autorun"
require_relative "../dilla"

# What makes a chord progression good, as far as it can be measured: smooth
# voice leading. The rules live in data/music_theory.json ("Keep each inner voice
# within a fourth of where it was; never double the 7th") and, until now, nothing
# held the authored voicings to them. Research behind the choice: voice-leading
# distance was the most consistently useful feature in an energy-based model fit
# to classical, pop and jazz chord corpora, and its unique effect was strongest
# for jazz (arXiv 1807.00790).
class VoiceLeadingTest < Minitest::Test
  NOTE = { "C" => 0, "D" => 2, "E" => 4, "F" => 5, "G" => 7, "A" => 9, "B" => 11 }.freeze
  ROOT = File.expand_path("..", __dir__)

  def rules = @rules ||= JSON.parse(File.read(File.join(ROOT, "data", "music_theory.json"))).fetch("voice_leading")

  def midi(name)
    m = name.match(/\A([A-G])([#b]*)(-?\d)\z/) or return nil
    12 * (m[3].to_i + 1) + NOTE.fetch(m[1]) + m[2].count("#") - m[2].count("b")
  end

  # Voices sorted low to high and paired by position; the cycle's wrap is a transition too.
  def audit(segments)
    voicings = segments.map { |segment| Array(segment["keys"]).filter_map { midi(_1) }.sort }.reject(&:empty?)
    moves = (voicings + [voicings.first]).each_cons(2).flat_map do |a, b|
      Array.new([a.size, b.size].min) { |i| (a[i] - b[i]).abs }
    end
    low, high = rules.fetch("range_midi")
    { chords: voicings.size, moves: moves,
      mean: moves.sum.to_f / moves.size,
      over: moves.count { _1 > rules.fetch("max_inner_move_semitones") },
      doubled_sevenths: voicings.count { |v| rules.fetch("avoid_doubling").any? { |pc| v.map { _1 % 12 }.count(pc) > 1 } },
      out_of_range: voicings.flatten.count { _1 < low || _1 > high } }
  end

  def pieces = Dilla.mirror_data.fetch("pieces")

  def test_the_five_written_pieces_keep_to_the_voice_leading_rules
    assert_equal 5, pieces.size
    pieces.each do |piece|
      a = audit(piece.fetch("segments"))
      title = piece.fetch("title")
      assert_equal 0, a[:doubled_sevenths], "#{title} doubles a 7th"
      assert_equal 0, a[:out_of_range], "#{title} leaves the playable range"
      assert_operator a[:mean], :<=, 2.5, "#{title} moves its voices #{a[:mean].round(2)} semitones on average"
      # Evening Canon leaps more than a fourth in 3 of 60 transitions (its canon
      # entries); no other piece does. Five percent is the ceiling, not a target.
      assert_operator a[:over].to_f / a[:moves].size, :<=, 0.05, "#{title}: #{a[:over]} of #{a[:moves].size} moves exceed a fourth"
    end
  end

  def test_the_audit_sees_a_leap_and_a_doubled_seventh
    leapy = [{ "keys" => %w[C3 E3 G3 B3] }, { "keys" => %w[C4 E4 G4 B4] }]
    a = audit(leapy)
    assert_equal 8, a[:over]
    doubled = audit([{ "keys" => %w[C3 E3 B3 B4] }])
    assert_equal 1, doubled[:doubled_sevenths]
  end
end
