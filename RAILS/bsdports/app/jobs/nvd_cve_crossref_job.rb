# frozen_string_literal: true

require "time"

class NvdCveCrossrefJob < ApplicationJob
  queue_as :bulk

  def self.enqueue_for(port_id:)
    reserve_and_enqueue(port_id:, slot_at: NvdRateLimit.reserve_slot)
  end

  def perform(port_id:, slot_at:)
    port = Port.find_by(id: port_id)
    return unless port

    if (later = deferred_slot(Time.iso8601(slot_at.to_s)))
      self.class.reserve_and_enqueue(port_id:, slot_at: later)
      return
    end

    result = NvdCve.crossref(port)
    action = result.status == :succeeded ? "PortCvesCrossreferenced" : "PortCvesCrossrefFailed"
    port.record_activity!(
      action,
      source_vertical: "bsdports",
      metadata: { status: result.status.to_s, advisory_count: result.count, error: result.error }
    )
  end

  # The time to wait for, or nil to run now: this job's slot is still ahead, a
  # stale reservation drew a fresh slot that is ahead, or the shared limit defers.
  def deferred_slot(scheduled_at)
    now = Time.current
    return scheduled_at if now < scheduled_at

    # A drained or delayed queue may run many expired reservations together.
    # Re-reserve stale jobs in order; only the first gets an immediate slot.
    if now >= scheduled_at + NvdRateLimit.interval
      scheduled_at = NvdRateLimit.reserve_slot
      return scheduled_at if scheduled_at > Time.current
    end
    NvdRateLimit.claim_or_defer
  end

  def self.reserve_and_enqueue(port_id:, slot_at:)
    set(wait_until: slot_at).perform_later(port_id:, slot_at: slot_at.iso8601(6))
  end
end
