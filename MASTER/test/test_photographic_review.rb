# frozen_string_literal: true

require "fileutils"
require "stringio"
require "tmpdir"
require_relative "helper"
require_relative "../lib/master/photographic_review"

# A photographic comparison is an editorial recommendation, never a release
# certificate. Every refusal is recorded as INCONCLUSIVE with its reason.
class TestPhotographicReview < Minitest::Test
  class Ledger
    attr_reader :records

    def initialize = @records = []

    def record(**fields)
      @records << fields
      fields.merge(status: "INCONCLUSIVE")
    end
  end

  class Host
    include Master::PhotographicReview

    attr_reader :ledger

    def initialize(reviewers: nil)
      @ledger = Ledger.new
      @council_io = StringIO.new
      @reviewers = reviewers
      @model = nil
    end

    def inputs(path)
      { path => File.binread(path) }
    end
  end

  FakeReviewer = Struct.new(:label)

  def setup
    @dir = Dir.mktmpdir("master-photo-")
  end

  def teardown = FileUtils.rm_r(@dir)

  def png(name, width: 4, height: 4, tail: "a")
    path = File.join(@dir, name)
    File.binwrite(path, "\x89PNG\r\n\x1a\n".b + [13].pack("N") + "IHDR" +
                       [width, height].pack("NN") + tail)
    path
  end

  def reviewers
    %w[first second third].map { |label| FakeReviewer.new(label) }
  end

  def test_a_single_photograph_is_refused_before_any_model_speaks
    host = Host.new
    result = host.compare_photographs([png("one.png")])

    assert_equal "INCONCLUSIVE", result.fetch(:status)
    assert_includes result.fetch(:reason), "at least two PNG photographs"
    assert_equal 1, host.ledger.records.size
    refute host.ledger.records.first.fetch(:ok), "a refusal records a failed receipt"
  end

  def test_a_non_png_selection_is_refused
    host = Host.new
    jpeg = File.join(@dir, "one.jpg")
    File.binwrite(jpeg, "\xff\xd8".b)

    result = host.compare_photographs([jpeg, png("two.png")])

    assert_includes result.fetch(:reason), "requires PNG photographs"
  end

  def test_three_distinct_reviewers_are_required_before_selection
    host = Host.new

    result = host.compare_photographs([png("one.png"), png("two.png", tail: "b")])

    assert_includes result.fetch(:reason), "three separately configured visual models required"
  end

  def test_identical_content_is_refused_even_with_three_reviewers
    host = Host.new(reviewers: reviewers)
    first = png("one.png")
    copy = File.join(@dir, "copy.png")
    FileUtils.cp(first, copy)

    result = host.compare_photographs([first, copy])

    assert_includes result.fetch(:reason), "distinct image content"
  end
end
