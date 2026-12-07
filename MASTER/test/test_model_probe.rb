# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/model_probe"

class TestModelProbe < Minitest::Test
  class Fixture
    attr_reader :label, :requests

    def initialize(label, local: true, correct: true, ignore_result: false, fixed_order: false, missing_id: false)
      @label, @local, @correct, @requests = label, local, correct, []
      @ignore_result, @fixed_order, @missing_id = ignore_result, fixed_order, missing_id
    end

    def local_repair?(_) = @local

    def chat(system:, history:, tools:)
      @requests << { system: system, history: history, tools: tools }
      request = history.fetch(0)
      if tools.any?
        if history.last.fetch(:role) == :tool
          return { text: @ignore_result ? "ignored" : history.last.fetch(:result), calls: [] }
        end
        nonce = request.fetch(:text)[/nonce ([a-f0-9]+)\./, 1]
        return { text: "", calls: [{ id: @missing_id ? nil : "probe-1", name: "probe_echo",
                                    args: { "nonce" => @correct ? nonce : "wrong" } }] }
      end
      colors = request.fetch(:image_pngs).map { |image| decode_color(image) }
      @first_order ||= colors
      colors = @first_order if @fixed_order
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
    assert_equal 2, @lead.requests.size
    history = @lead.requests.last.fetch(:history)
    assert_equal %i[user assistant tool], history.map { |message| message.fetch(:role) }
    assert_equal history[1].fetch(:calls).first.fetch(:id), history.last.fetch(:id)
    refute_includes history.first.fetch(:text), history.last.fetch(:result)
    @reviewers.each do |reviewer|
      assert_equal 2, reviewer.requests.size
      orders = reviewer.requests.map do |request|
        assert_empty request.fetch(:tools)
        images = request.fetch(:history).first.fetch(:image_pngs)
        assert_equal 4, images.size
        images
      end
      refute_equal(*orders)
    end
  end

  def test_incorrect_image_order_or_tool_result_is_inconclusive
    bad = Fixture.new("fixture:bad", correct: false)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [bad]).status
    assert_equal "INCONCLUSIVE", probe(lead: bad).status
  end

  def test_tool_request_without_consuming_result_is_inconclusive
    bad = Fixture.new("fixture:bad", ignore_result: true)
    assert_equal "INCONCLUSIVE", probe(lead: bad).status
    assert_equal 2, bad.requests.size
    missing = Fixture.new("fixture:missing", missing_id: true)
    assert_equal "INCONCLUSIVE", probe(lead: missing).status
    assert_equal 1, missing.requests.size
  end

  def test_repeating_the_first_image_answer_is_inconclusive
    bad = Fixture.new("fixture:fixed", fixed_order: true)
    assert_equal "INCONCLUSIVE", probe(reviewers: @reviewers.first(2) + [bad]).status
    assert_equal 2, bad.requests.size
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
