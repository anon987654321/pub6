# frozen_string_literal: true

require "shared/contracts"
Shared::Contracts.require_contract("master_client")

module Shared
  # One messenger adapter for every mounted app. It talks to MASTER through authenticated
  # ingress, so brgen and Amber invite the same runtime rather than
  # maintaining separate assistant personalities or memory.
  class MasterMessenger
    def initialize(client: ::Contracts::MasterClient::Client.new)
      @client = client
    end

    def available? = @client.available?

    def reply(messages:, sender:, message:, session_key:, channel:, context: nil)
      result = @client.turn(
        prompt(messages:, sender:, message:, context:),
        session_key:,
        channel:,
      )
      return unless result["ok"]

      output = result["output"]
      output if output.is_a?(String) && !output.strip.empty?
    rescue StandardError => e
      Rails.logger.warn("master_messenger: no reply: #{e.class}: #{e.message}") if defined?(Rails.logger)
      nil
    end

    private

    def prompt(messages:, sender:, message:, context:)
      <<~TEXT
        You are MASTER, the shared assistant invited into a messenger conversation.
        You are a participant, not the owner of the conversation. Answer the latest human
        message directly, preserve participant privacy, and never invent access to data or actions.
        Use the supplied context; acknowledge when current evidence is unavailable.
        #{context_section(context)}
        Conversation:
        #{transcript(messages)}

        Latest sender: #{sender_name(sender)}
        Latest message:
        #{message_text(message)}
      TEXT
    end

    def context_section(context)
      value = context.to_s.strip
      value.empty? ? "" : "Additional context:\n#{value}\n"
    end

    def transcript(messages)
      Array(messages).map { |row| "#{sender_name(row.sender)}: #{message_text(row)}" }.join("\n")
    end

    def message_text(message)
      message.respond_to?(:body) ? message.body.to_s : message.content.to_s
    end

    def sender_name(sender)
      sender.respond_to?(:channel_handle) ? sender.channel_handle : sender.display_name
    end
  end
end
