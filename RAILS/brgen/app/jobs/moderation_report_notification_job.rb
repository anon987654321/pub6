# frozen_string_literal: true

class ModerationReportNotificationJob < ApplicationJob
  queue_as :default

  def perform(report_id)
    report = ModerationReport.find_by(id: report_id)
    return unless report

    admin = User.find_by(email_address: ENV.fetch("BRGEN_ADMIN_EMAIL", "admin@brgen.no"))
    return unless admin

    title, body = I18n.with_locale(admin.reading_locale) do
      [ I18n.t("report_picker.notice_title"),
        "#{I18n.t("report_picker.reasons.#{report.reason}")} (#{report.reportable_type} #{report.reportable_id})" ]
    end
    Notification.create!(user: admin, actor: report.user, kind: "custom", title:, body:, notifiable: report)
  end
end
