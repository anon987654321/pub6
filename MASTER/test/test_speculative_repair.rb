# frozen_string_literal: true

require "json"
require "stringio"
require_relative "helper"
require_relative "../lib/master/speculative_repair"

# A small model drafts and a large model verifies. The verifier accepts only
# an explicit ACCEPT, so a garbled or empty review can never approve a patch.
class TestSpeculativeRepair < Minitest::Test
  class FakeProvider
    attr_reader :requests

    def initialize(label, reply)
      @label = label
      @reply = reply
      @requests = []
    end

    def label = @label

    def chat(**request)
      @requests << request
      @reply
    end
  end

  def draft_reply
    { text: "edited two files", calls: [{ name: "edit", args: { path: "a.rb" } }] }
  end

  def repair(verifier_text)
    @log = StringIO.new
    @draft = FakeProvider.new("small", draft_reply)
    @verify = FakeProvider.new("large", { text: verifier_text })
    Master::SpeculativeRepair.new(draft: @draft, verify: @verify, io: @log)
  end

  def test_the_draft_reply_is_returned_and_logged_with_its_call_count
    subject = repair("ACCEPT looks fine")

    reply = subject.draft(system: "sys", task: "fix the failing test", tools: [:edit])

    assert_equal draft_reply, reply
    assert_includes @log.string, "small: drafting"
    assert_includes @log.string, "calls=1"
    assert_equal "fix the failing test", @draft.requests.first[:history].first[:text]
  end

  def test_the_verifier_accepts_only_an_explicit_accept_and_sees_the_calls
    accepted = repair("accept: correct")
    approved = accepted.run(system: "sys", task: "fix it", tools: [:edit]) { "state after edits" }

    assert approved, "a lower-case accept with a reason approves the draft"
    review = @verify.requests.first[:history].first[:text]
    assert_includes review, "REVIEW PROPOSED EDITS"
    assert_includes review, "state after edits"
    assert_includes review, "edit"
    assert_includes @log.string, "ACCEPTED"
  end

  def test_a_rejection_and_an_empty_review_both_refuse_the_draft
    [["REJECT: breaks the build", false], ["", false], [nil, false], ["ACCEPTED", true]].each do |text, expected|
      subject = repair(text)
      assert_equal expected, subject.run(system: "sys", task: "fix it", tools: []) { "state" },
                   "verifier text #{text.inspect} must#{expected ? '' : ' not'} approve"
    end
  end
end
