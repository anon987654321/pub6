# frozen_string_literal: true

module Master
  # The runtime owns retry decisions. A provider interruption is retried only
  # when its message names a transport condition, never for a permanent
  # refusal such as an invalid credential. Delay grows exponentially and is
  # capped, so a long outage cannot turn into a request storm.
  module RetryPolicy
    TRANSIENT = /
      transport\ unavailable |
      timed\ out |
      deadline |
      circuit\ open |
      incomplete\ stream |
      provider\ stream\ error |
      provider\ stopped\ before\ completing |
      internal\ provider\ error |
      connection\ (?:refused|reset|closed) |
      ECONN(?:REFUSED|RESET|ABORTED) |
      ETIMEDOUT |
      EHOSTUNREACH |
      SocketError |
      HTTP\ (?:408|429|5\d\d)
    /ix

    PERMANENT = /
      authentication |
      unauthorized |
      forbidden |
      invalid\ api\ key |
      invalid\ model |
      model\ not\ found |
      context\ overflow |
      context\ window |
      unsupported |
      payment\ required |
      quota\ exhausted |
      billing
    /ix

    Decision = Struct.new(:retryable, :reason, :attempt, :delay_s, keyword_init: true) do
      def retry? = retryable
    end

    DEFAULT_ATTEMPTS = 3
    DEFAULT_BASE_S = 0.5
    DEFAULT_CAP_S = 8.0

    module_function

    def classify(message)
      text = message.to_s
      return :permanent if PERMANENT.match?(text)
      return :transient if TRANSIENT.match?(text)

      :unknown
    end

    def transient?(message) = classify(message) == :transient
    def permanent?(message) = classify(message) == :permanent

    # attempt is one-based: the first retry after the initial failure is 1.
    def delay(attempt, base: DEFAULT_BASE_S, cap: DEFAULT_CAP_S, jitter: 0.0, rng: Random)
      raise ArgumentError, "attempt must be positive" unless attempt.is_a?(Integer) && attempt.positive?

      growth = [base.to_f * (2**(attempt - 1)), cap.to_f].min
      growth * (1.0 + jitter.to_f * rng.rand)
    end

    def decide(attempt:, message:, max_attempts: DEFAULT_ATTEMPTS, base: DEFAULT_BASE_S,
               cap: DEFAULT_CAP_S, jitter: 0.0, rng: Random, kind: nil)
      kind ||= classify(message)
      return Decision.new(retryable: false, reason: "permanent", attempt: attempt, delay_s: 0.0) if kind == :permanent
      if kind == :unknown
        return Decision.new(retryable: false, reason: "unclassified", attempt: attempt, delay_s: 0.0)
      end
      if attempt > max_attempts
        return Decision.new(retryable: false, reason: "exhausted", attempt: attempt, delay_s: 0.0)
      end

      Decision.new(retryable: true, reason: "transient", attempt: attempt,
                   delay_s: delay(attempt, base: base, cap: cap, jitter: jitter, rng: rng))
    end

    def wait(seconds, sleeper: ->(value) { ::Kernel.sleep(value) })
      sleeper.call(seconds) if seconds.positive?
    end
  end
end
