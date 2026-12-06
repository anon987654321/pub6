# frozen_string_literal: true

class NvdRateLimit < ApplicationRecord
  NAME = "nvd"
  # NVD serves one request every 6 seconds unkeyed, and ten times that rate keyed.
  UNKEYED_INTERVAL = 6.seconds
  KEYED_INTERVAL = 0.6.seconds

  validates :name, presence: true, uniqueness: true

  # Find first: with the row present, create! fails validation before the unique
  # index can raise the RecordNotUnique that create_or_find_by! rescues. The
  # rescue covers two workers racing to create the first row.
  def self.singleton
    find_by(name: NAME) || create_or_find_by!(name: NAME)
  rescue ActiveRecord::RecordInvalid
    find_by!(name: NAME)
  end

  def self.interval
    ENV["NVD_API_KEY"].present? ? KEYED_INTERVAL : UNKEYED_INTERVAL
  end

  # Reserve a distinct delayed-job slot with compare-and-swap. This avoids
  # relying on row locks that SQLite does not implement as row-level locks.
  def self.reserve_slot
    row = singleton

    loop do
      now = Time.current
      previous = row.reload.next_allowed_at
      slot = [ previous || now, now ].max
      relation = where(id: row.id)
      relation = previous ? relation.where(next_allowed_at: previous) : relation.where(next_allowed_at: nil)
      changed = relation.update_all(next_allowed_at: slot + interval, updated_at: now)
      return slot if changed == 1
    end
  end

  # Atomically reserve the actual request start too. Scheduled jobs can become
  # overdue while a queue is drained; this check prevents overdue work bursting
  # against NVD even when its original reserved time has passed.
  def self.claim_or_defer
    row = singleton

    loop do
      now = Time.current
      previous = row.reload.last_request_at
      allowed_at = [ previous ? previous + interval : now, now ].max
      return allowed_at if allowed_at > now

      relation = where(id: row.id)
      relation = previous ? relation.where(last_request_at: previous) : relation.where(last_request_at: nil)
      changed = relation.update_all(last_request_at: now, updated_at: now)
      return nil if changed == 1
    end
  end
end
