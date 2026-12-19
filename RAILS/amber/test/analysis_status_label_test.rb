# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Amber's jobs use bounded hourly drains on vm23 rather than a resident
# supervisor; see OPENBSD/mirror/etc/crontab.vm23 and
# OPENBSD/mirror/usr/local/bin/drain-jobs.sh. The status label distinguishes an active
# worker, work waiting for a scheduled drain, and an unreadable queue status.
class AnalysisStatusLabelTest < ActionView::TestCase
  include ApplicationHelper

  setup { Rails.cache.delete("amber:queue:worker_present") }
  teardown { Rails.cache.delete("amber:queue:worker_present") }

  test "pending reads as pending while a worker is heartbeating" do
    SolidQueue::Process.create!(kind: "Worker", name: "worker-test", pid: 1,
                                last_heartbeat_at: Time.current)

    assert_equal I18n.t("items.analysis.pending"), analysis_status_label("pending")
  end

  test "pending says the processing is off when no worker is registered" do
    assert_equal I18n.t("items.analysis.pending_no_worker"), analysis_status_label("pending")
  end

  # A supervisor that died leaves its row behind. A stale heartbeat is not a
  # running worker, and treating it as one is how the promise keeps saying itself
  # after the thing that could keep it has gone.
  test "a stale heartbeat does not count as a running worker" do
    SolidQueue::Process.create!(kind: "Worker", name: "worker-stale", pid: 2,
                                last_heartbeat_at: 1.hour.ago)

    assert_equal I18n.t("items.analysis.pending_no_worker"), analysis_status_label("pending")
  end

  # An unreadable queue is neither proof of an active worker nor proof that no
  # worker exists. Force the query failure so this assertion is deterministic
  # whether the test database has the Solid Queue schema or not.
  test "an unreachable queue database reports an unknown status" do
    SolidQueue::Process.stub(:where, ->(**_kwargs) { raise ActiveRecord::StatementInvalid, "queue unavailable" }) do
      assert_equal I18n.t("items.analysis.pending_unknown"), analysis_status_label("pending")
    end
  end

  test "every other status is unaffected" do
    {
      "photo_polish_done" => "items.analysis.photo_polish_done",
      "photo_polish_failed" => "items.analysis.photo_polish_failed",
      "photo_polish_skipped" => "items.analysis.photo_polish_skipped",
      "no_photos" => "items.analysis.no_photos",
    }.each do |status, key|
      assert_equal I18n.t(key), analysis_status_label(status)
    end
  end
end
