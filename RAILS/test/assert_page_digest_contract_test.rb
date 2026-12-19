# frozen_string_literal: true

require "minitest/autorun"
require_relative "../__shared/lib/shared/test_defaults"

# A failing page assertion must not print the page. The digest helper in
# Shared::TestDefaults says what rendered and stops there; the full body
# stays out of the failure message (LLM-ergonomics ledger, item 4). The
# behaviour receipt exercises the shipped module directly.
class AssertPageDigestContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  DEFAULTS = File.join(ROOT, "RAILS/__shared/lib/shared/test_defaults.rb")

  FakeResponse = Data.define(:body, :status)
  FakeRequest = Data.define(:path)

  class Harness
    include Shared::TestDefaults::AssertPageDigest

    attr_accessor :response, :request

    def initialize(body:, status: 200, path: "/posts/new")
      @response = FakeResponse.new(body: body, status: status)
      @request = FakeRequest.new(path: path)
    end

    def assert(condition, message = nil)
      raise Minitest::Assertion, (message.is_a?(Proc) ? message.call : message.to_s) unless condition
    end
  end

  def test_the_shared_defaults_install_the_helper_on_integration_tests
    source = File.read(DEFAULTS)
    assert_includes source, "ActionDispatch::IntegrationTest.include(AssertPageDigest)"
    assert_match(/def assert_page_includes\(needle, message = nil\)/, source)
  end

  def test_a_failed_page_assertion_prints_a_digest_not_the_page
    body = "x" * 5_000 + "needle-less tail"
    harness = Harness.new(body: body)

    error = assert_raises(Minitest::Assertion) { harness.assert_page_includes("the missing words") }

    assert_includes error.message, "expected /posts/new to include \"the missing words\""
    assert_includes error.message, "status: 200, body length: #{body.length}"
    assert_includes error.message, "head: \""
    assert_includes error.message, "needle-less tail\""
    # A 5,016-char body must not travel with the failure; the digest stays
    # under a kilobyte.
    assert_operator error.message.length, :<, 1_000, "the digest must not carry the body"
  end

  def test_a_passing_page_assertion_stays_a_pass
    harness = Harness.new(body: "Velkommen til Bergen")

    harness.assert_page_includes("Velkommen til Bergen")
  end
end
