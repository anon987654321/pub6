# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# A crossref runs only at its reserved slot and inside the shared NVD rate
# limit; otherwise it re-enqueues itself for the time it was told to wait.
class NvdCveCrossrefJobTest < ActiveSupport::TestCase
  setup do
    platform = platforms(:openbsd)
    category = Category.create!(platform:, name: "devel", slug: "devel")
    @port = Port.create!(platform:, category:, name: "git", version: "2.45", pkgpath: "devel/git")
    @now = Time.zone.parse("2026-10-21 12:00:00")
    @enqueued = []
  end

  def run_at(slot, reserve: nil, defer: nil)
    crossrefs = []
    result = NvdCve::Result.new(status: :succeeded, count: 2, error: nil)
    NvdCveCrossrefJob.stub(:reserve_and_enqueue, ->(port_id:, slot_at:) { @enqueued << [ port_id, slot_at ] }) do
      NvdRateLimit.stub(:interval, 6.seconds) do
        NvdRateLimit.stub(:reserve_slot, -> { reserve }) do
          NvdRateLimit.stub(:claim_or_defer, -> { defer }) do
            NvdCve.stub(:crossref, ->(port) { crossrefs << port.id && result }) do
              Time.stub(:current, @now) do
                NvdCveCrossrefJob.new.perform(port_id: @port.id, slot_at: slot.iso8601(6))
              end
            end
          end
        end
      end
    end
    crossrefs
  end

  test "a slot still ahead waits for that slot" do
    slot = @now + 3.seconds
    assert_empty run_at(slot)
    assert_equal [ [ @port.id, slot ] ], @enqueued
  end

  test "a stale reservation waits for the fresh slot it draws" do
    fresh = @now + 4.seconds
    assert_empty run_at(@now - 10.seconds, reserve: fresh)
    assert_equal [ [ @port.id, fresh ] ], @enqueued
  end

  test "a current slot waits when the shared limit defers it" do
    allowed = @now + 2.seconds
    assert_empty run_at(@now, defer: allowed)
    assert_equal [ [ @port.id, allowed ] ], @enqueued
  end

  test "a stale reservation whose fresh slot is now runs" do
    assert_equal [ @port.id ], run_at(@now - 10.seconds, reserve: @now)
    assert_empty @enqueued
  end

  test "a current slot inside the limit crossrefs and records it" do
    assert_equal [ @port.id ], run_at(@now)
    assert_empty @enqueued
  end
end
