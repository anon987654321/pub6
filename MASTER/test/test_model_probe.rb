# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/model_probe"

class TestModelProbe < Minitest::Test
  class Fixture
    attr_reader :label, :requests

    def initialize(label, local: true, correct: true)
      @label, @local, @correct, @requests = label, local, correct, []
    end

    def local_repair?(_) = @local

    def chat(system:, history:, tools:)
      @requests << { system: system, history: history, tools: tools }
      request = history.fetch(0)
      if tools.any?
        nonce = request.fetch(:text)[/nonce ([a-f0-9]+)\./, 1]
        return { text: "", calls: [{ name: "probe_echo", args: { "nonce" => @correct ? nonce : "wrong" } }] }
      end
      colors = request.fetch(:image_pngs).map { |image| decode_color(image) }
      { text: JSON.generate(@correct ? colors : colors.reverse), calls: [] }
    end

    def decode_color(encoded)
      png = Base64.strict_decode64(encoded)
      raise "invalid fixture PNG" unless png.start_with?("\x89PNG\r\n\x1a\n".b)

      length = png.byteslice(33, 4).unpack1("N")
      raise "missing IDAT" unless png.byteslice(37, 4) == "IDAT"

      rgb = Zlib.inflate(png.byteslice(41, length)).byteslice(1, 3).bytes
      Master::ModelProbe::COLORS.key(rgb)
    end
  end

  def setup
    @io = StringIO.new
    @lead = Fixture.new("fixture:lead")
    @reviewers = 3.times.map { |i| Fixture.new("fixture:#{i}") }
  end

  def probe(reviewers: @reviewers, lead: @lead, env: {})
    Master::ModelProbe.new(env: env, io: @io, lead: lead,
      reviewers: reviewers, vision: reviewers.first).run
  end

  def test_tool_and_four_image_probes_report_observed_capability_only
    result = probe
    assert_equal "PASS", result.status
    assert_includes result.reason, "full context, repair and aesthetic acceptance unverified"
    assert_equal 1, @lead.requests.size
    @reviewers.each do |reviewer|
      request = reviewer.requests.fetch(0)
      assert_empty request.fetch(:tools)
      assert_equal 4, request.fetch(:history).first.fetch(:image_pngs).size
    end
  end

  def test_incorrect_image_order_or_tool_result_is_inconclusive
    bad = Fixture.new("fixture:bad", correct: false)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [bad]).status
    assert_equal "INCONCLUSIVE", probe(lead: bad).status
  end

  def test_missing_duplicate_or_nonlocal_reviewers_do_not_establish_readiness
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2)).status
    assert_equal "INCONCLUSIVE", probe(reviewers: [@reviewers.first] * 3).status
    remote = Fixture.new("fixture:remote", local: false)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [remote]).status
    assert_empty remote.requests
    assert @reviewers.all? { |reviewer| reviewer.requests.empty? }
  end

  def test_production_does_not_send_even_synthetic_prompts
    assert_equal "REFUSED", probe(env: { "MASTER_PRODUCTION" => "1" }).status
    assert_empty @lead.requests
    assert @reviewers.all? { |reviewer| reviewer.requests.empty? }
  end
end
