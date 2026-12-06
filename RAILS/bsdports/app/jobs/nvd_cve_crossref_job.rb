# frozen_string_literal: true

require "time"

class NvdCveCrossrefJob < ApplicationJob
  queue_as :bulk

  def self.enqueue_for(port_id:)
    reserve_and_enqueue(port_id:, slot_at: NvdRateLimit.reserve_slot)
  end

  def self.reserve_and_enqueue(port_id:, slot_at:)
    set(wait_until: slot_at).perform_later(port_id:, slot_at: slot_at.iso8601(6))
  end

  def perform(port_id:, slot_at:)
    port = Port.find_by(id: port_id)
    return unless port

    if (deferral = claim_slot(slot_at))
      self.class.reserve_and_enqueue(port_id:, slot_at: deferral)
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

  private

  # The moment to retry at while the job may not run yet, or nil when it holds
  # a rate-limit slot now. A drained or delayed queue may run many expired
  # reservations together, so a stale job re-reserves and only the first of
  # that batch gets an immediate slot.
  def claim_slot(slot_at)
    scheduled_at = Time.iso8601(slot_at.to_s)
    now = Time.current

    return scheduled_at if now < scheduled_at

    if now >= scheduled_at + NvdRateLimit.interval
      fresh = NvdRateLimit.reserve_slot
      return fresh if fresh > Time.current
    end

    NvdRateLimit.claim_or_defer
  end
end
