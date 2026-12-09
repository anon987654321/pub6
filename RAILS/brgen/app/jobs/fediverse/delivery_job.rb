# frozen_string_literal: true

module Fediverse
  # One signed POST to one inbox.
  #
  # Per inbox rather than per activity, so one unreachable instance retries on
  # its own instead of holding up delivery to everyone else — which is what a
  # single job looping over every follower would do.
  class DeliveryJob < ApplicationJob
    queue_as :bulk
    # One delivery of one activity to one inbox at a time; a retry and a fresh
    # enqueue of the same activity must not both reach the remote server.
    limits_concurrency to: 1, duration: 10.minutes, on_conflict: :discard,
                       key: ->(args) { "fedi-#{Digest::SHA256.hexdigest("#{args[:inbox_url]}|#{args[:payload]}")}" }

    # Bound retries of transport failures and retryable HTTP responses.
    retry_on StandardError, wait: :polynomially_longer, attempts: 5

    def perform(inbox_url:, user_id:, payload:)
      user = User.find_by(id: user_id)
      return if user.nil? || !user.federated?
      # A block that only works on the way in is a block that leaks on the way
      # out: this instance would still be posting to theirs.
      return if FediBlock.blocked_uri?(inbox_url)

      response = Client.post_signed(
        url: inbox_url,
        body: payload,
        key: user.signing_key,
        key_id: user.key_id
      )

      # Transport failures raise into Active Job's bounded retry policy.
      # A refused destination or response body is terminal.
      if response.nil?
        Rails.logger.warn("fediverse delivery refused")
        return
      end
      return if response.is_a?(Net::HTTPSuccess)

      code = response.code.to_i
      raise "fediverse delivery failed: HTTP #{code}" if code == 429 || code >= 500

      Rails.logger.warn("fediverse delivery rejected: HTTP #{code}")
    end
  end
end
