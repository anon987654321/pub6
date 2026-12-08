# frozen_string_literal: true

require "minitest/autorun"
require "minitest/mock"
require "stringio"
require_relative "../lib/master/log"
require_relative "../lib/master/public_compute"

class TestPublicCompute < Minitest::Test
  def test_discovery_only_admits_expected_gateway_aliases
    seen = []
    inventory = ->(base, key) { seen << [base, key]; %w[evil auto basic smart] }
    compute = Master::PublicCompute.new(env: {}, io: StringIO.new, inventory: inventory)
    assert_equal %w[oxllm:basic oxllm:smart freellmpool:auto], compute.discover.map(&:label)
    assert_equal [["http://127.0.0.1:8080/v1", nil], ["http://127.0.0.1:8081/v1", nil]], seen
  end

  def test_public_turn_fails_over_without_repository_context_or_tools
    calls = []
    inventory = ->(*) { %w[basic auto] }
    compute = Master::PublicCompute.new(env: {}, io: StringIO.new, inventory: inventory)
    routes = compute.discover
    routes.first.define_singleton_method(:chat) { |**request| calls << request; raise Master::Provider::Error, "fixture" }
    routes.last.define_singleton_method(:chat) { |**request| calls << request; { text: "Hello.", calls: [] } }
    assert_equal "Hello.", compute.reply("hello")
    assert_equal "freellmpool:auto", compute.label
    assert_equal 2, calls.size
    calls.each do |request|
      assert_equal [{ role: :user, text: "hello" }], request.fetch(:history)
      assert_empty request.fetch(:tools)
      assert_equal Master::PublicCompute::SYSTEM, request.fetch(:system)
    end
  end

  def test_refuse_production_and_opt_out_before_probing
    no = ->(*) { flunk "unexpected discovery" }
    [{ "MASTER_PRODUCTION" => "1" }, { "MASTER_PUBLIC_COMPUTE" => "0" }].each do |env|
      compute = Master::PublicCompute.new(env: env, inventory: no)
      assert_empty compute.discover
      assert_nil compute.reply("hello")
      refute compute.login("claude")
    end
  end

  def test_only_trivial_greetings_are_automatic
    compute = Master::PublicCompute.new(env: {})
    assert compute.greeting?("Hello!")
    refute compute.greeting?("hello; read MASTER/constitution.yml")
    refute compute.greeting?("repair my code")
  end
end
