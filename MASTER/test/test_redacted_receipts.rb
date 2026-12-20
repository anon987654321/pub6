# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/receipts"
require "json"

class TestRedactedReceipts < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @ledger = Master::Ledger.new(dir: @dir)
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def record(tool:, target:, ok: true, exit: nil, before: nil, after: nil, output: nil, verification: nil, subject: nil, intent: nil)
    @ledger.record(tool: tool, target: target, ok: ok, exit: exit, before: before, after: after, output: output, verification: verification, subject: subject, intent: intent)
  end

  def test_redacted_receipts_contains_metadata_only
    record(tool: "read", target: "RAILS/brgen/app/models/user.rb", ok: true, output: "secret content")
    redacted = @ledger.redacted_receipts
    assert_equal 1, redacted.size
    r = redacted.first
    assert_equal "read", r[:tool]
    assert_equal "RAILS/brgen/app/models/user.rb", r[:target]
    assert r[:ok]
    assert_nil r[:exit]
    assert_nil r[:before]
    assert_nil r[:after]
    refute_nil r[:output_sha256]
    assert_equal 64, r[:output_sha256].length
  end

  def test_redacted_receipts_redacts_raw_content
    record(tool: "edit", target: "RAILS/amber/app/models/post.rb", ok: true,
           before: "def secret_method\nend\n", after: "def public_method\nend\n")
    redacted = @ledger.redacted_receipts
    r = redacted.first
    refute_equal "def secret_method\nend\n", r[:before]
    refute_equal "def public_method\nend\n", r[:after]
    assert_equal 64, r[:before].length
    assert_equal 64, r[:after].length
  end

  def test_redacted_receipts_preserves_digests
    digest = "a" * 64
    record(tool: "edit", target: "RAILS/brgen/app/models/user.rb", ok: true,
           before: digest, after: digest)
    redacted = @ledger.redacted_receipts
    r = redacted.first
    assert_equal digest, r[:before]
    assert_equal digest, r[:after]
  end

  def test_redacted_receipts_compacts_nil_fields
    record(tool: "run", target: "RAILS/test", ok: true, exit: 0)
    redacted = @ledger.redacted_receipts
    r = redacted.first
    refute r.key?(:before)
    refute r.key?(:after)
    refute r.key?(:verification)
    refute r.key?(:subject)
    refute r.key?(:intent)
  end

  def test_redacted_summary_counts_state
    record(tool: "write", target: "RAILS/brgen/app/models/user.rb", ok: true, before: "old", after: "new")
    record(tool: "edit", target: "RAILS/amber/app/models/post.rb", ok: true, before: "old", after: "new")
    record(tool: "run", target: "RAILS/test", ok: true, exit: 0)
    summary = @ledger.redacted_summary
    assert_equal 3, summary[:receipts]
    assert_equal 2, summary[:writes] # write + edit, both ok=true with before!=after
    assert summary.key?(:unreviewed)
    assert summary.key?(:integration_gap)
    # verification is only present when a verification receipt exists
  end

  def test_empty_ledger_redacts_to_empty
    redacted = @ledger.redacted_receipts
    assert_empty redacted
    summary = @ledger.redacted_summary
    assert_equal 0, summary[:receipts]
    assert_equal 0, summary[:writes]
  end
end
