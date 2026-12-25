# frozen_string_literal: true

class QueueFailureDigestJob < ApplicationJob
  queue_as :bulk

  ADMIN_EMAIL = ENV.fetch("BRGEN_ADMIN_EMAIL", "admin@brgen.no")

  def perform
    rows = failed_execution_rows
    refunds = refund_failure_rows
    returns = return_failure_rows
    return if rows.empty? && refunds.empty? && returns.empty?

    queue = Shared::QueueFailureSummary.call(rows, app: "brgen") unless rows.empty?
    body = [ queue, refund_summary(refunds), return_summary(returns) ].compact.join("\n\n")
    QueueFailureMailer.daily_digest(body, to: ADMIN_EMAIL).deliver_now
    Shared::EventEmitter.call("brgen.queue.dead_letter_digest", body:) if defined?(Shared::EventEmitter)
  end

  private

  # A refund the sweep keeps retrying is a successful job with money still owed.
  # Nothing in solid_queue_failed_executions names it, so this joins the digest.
  def refund_failure_rows
    Takeaway::Order
      .refund_owed
      .where("refund_failed_attempts >= ?", Takeaway::Order::Payment::REFUND_ALERT_AFTER)
      .order(refund_failed_attempts: :desc, refund_failed_at: :desc)
      .limit(20)
      .pluck(:id, :refund_failed_attempts, :refund_failed_at)
  rescue StandardError => e
    Ground::Swallow.log(e, context: "QueueFailureDigestJob.refund_failure_rows")
    []
  end

  # The same for a refund on a returned parcel: the job retries it quietly.
  def return_failure_rows
    Marketplace::Return
      .refund_owed
      .where("refund_failed_attempts >= ?", Takeaway::Order::Payment::REFUND_ALERT_AFTER)
      .order(refund_failed_attempts: :desc, refund_failed_at: :desc)
      .limit(20)
      .pluck(:id, :refund_failed_attempts, :refund_failed_at)
  rescue StandardError => e
    Ground::Swallow.log(e, context: "QueueFailureDigestJob.return_failure_rows")
    []
  end

  def return_summary(rows)
    return if rows.empty?

    lines = rows.map do |id, attempts, last|
      "return #{id}: #{attempts} failed refund attempt(s), last at #{last}"
    end
    "marketplace returns refund owed\n" + lines.join("\n")
  end

  def refund_summary(rows)
    return if rows.empty?

    lines = rows.map do |id, attempts, last|
      "order #{id}: #{attempts} failed refund attempt(s), last at #{last}"
    end
    "takeaway refunds owed\n" + lines.join("\n")
  end

  def failed_execution_rows
    connection = queue_connection
    sql = <<~SQL
      SELECT j.class_name, j.queue_name, COUNT(*) AS failures, MAX(f.created_at) AS last_failed_at
      FROM solid_queue_failed_executions f
      JOIN solid_queue_jobs j ON j.id = f.job_id
      GROUP BY j.class_name, j.queue_name
      ORDER BY failures DESC, last_failed_at DESC
    SQL
    connection.exec_query(sql).to_a.map { |row| row.transform_keys(&:to_sym) }
  rescue StandardError => e
    Ground::Swallow.log(e, context: "QueueFailureDigestJob.failed_execution_rows")
    []
  end

  def queue_connection
    if defined?(SolidQueue::Job) && SolidQueue::Job.respond_to?(:connection)
      SolidQueue::Job.connection
    else
      ActiveRecord::Base.connection
    end
  end
end
