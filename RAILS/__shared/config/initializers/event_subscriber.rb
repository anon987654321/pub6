# frozen_string_literal: true

module Shared
  class EventLogSubscriber
    def emit(event)
      payload = (event[:payload] || {}).map { |key, value| field(key, value) }.join(" ")
      source = event[:source_location]
      location = source ? " at #{source[:filepath]}:#{source[:lineno]}" : ""
      Rails.logger.info("[#{event[:name]}] #{payload}#{location}")
    end

    private

    # A value holding a space, an equals sign or a quote is quoted, so it cannot
    # forge a second field or a second log line.
    def field(key, value)
      text = value.to_s
      text.match?(/[\s"=]/) ? "#{key}=#{text.inspect}" : "#{key}=#{text}"
    end
  end
end

Rails.application.config.after_initialize do
  next unless defined?(Rails.event)

  Rails.event.subscribe(Shared::EventLogSubscriber.new)
end
