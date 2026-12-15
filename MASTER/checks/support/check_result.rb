# frozen_string_literal: true

module Deploy
  # The result every instrument under MASTER/checks, and
  # MASTER/tools/rails/crawl_probe.rb, returns.
  #
  # Four outcomes, not two: :passed, :failed, :inconclusive (the check declined
  # to measure) and :errored (the check tried and broke). Only :passed may claim
  # success, so a check that could not run never prints the line of one that ran
  # and found nothing.
  class CheckResult
    attr_reader :failures, :warnings, :unchecked, :errors, :checks_ran

    TRUTHY = %w[1 true yes on].freeze

    # CHECK_STRICT_INCONCLUSIVE=1 turns "nothing measured" into a failure, for a
    # host where every precondition is supposed to be present.
    def self.strict_inconclusive?(env = ENV)
      TRUTHY.include?(env["CHECK_STRICT_INCONCLUSIVE"].to_s.strip.downcase)
    end

    # The caller names the check because an exception message rarely does.
    def self.from_error(exception, check:, backtrace_lines: 3)
      trace = Array(exception.backtrace).first(backtrace_lines).join(" | ")
      new.errored!(
        "#{check} raised #{exception.class}: #{exception.message}#{trace.empty? ? '' : " @ #{trace}"}",
      )
    end

    def initialize
      @failures = []
      @warnings = []
      @unchecked = []
      @errors = []
      @checks_ran = 0
      @incomplete = false
    end

    def fail(message) = @failures << message

    def warn(message) = @warnings << message

    # The check itself broke. This stays apart from a finding about the tree, so
    # the report names the broken instrument; it still exits non-zero.
    def errored!(reason)
      @errors << reason
      self
    end

    # Name the missing precondition, not the check: "no Chrome/Chromium" reads as
    # a fixable environment fact, "geometry not measured" as a mystery.
    def inconclusive!(reason)
      @unchecked << reason
      self
    end

    # The check measured something, but not everything it declares. Its outcome is
    # :inconclusive whatever else passed.
    def incomplete!(reason)
      @incomplete = true
      inconclusive!(reason)
    end

    # Count checks that ran. A pass that skipped one precondition reports it
    # without being mistaken for a check that measured nothing.
    def checked!(count = 1)
      @checks_ran += count
      self
    end

    # No failure or broken check so far; only `outcome` says whether it passed.
    def ok? = @failures.empty? && @errors.empty?

    def incomplete? = @incomplete

    # Every declared check ran.
    def conclusive? = @unchecked.empty?

    def outcome
      return :failed unless @failures.empty?
      return :errored unless @errors.empty?
      return :failed if measured_nothing? && self.class.strict_inconclusive?

      measured_nothing? || incomplete? ? :inconclusive : :passed
    end

    def render(success_message = nil)
      emit("Warnings:", @warnings)
      emit("Not checked:", @unchecked)
      emit("Check errors (no verdict produced):", @errors)
      emit("Failures:", @failures)

      case outcome
      when :errored
        puts "errored: the check itself broke - #{@errors.size} error(s) above; this run cannot pass"
      when :failed then render_failed
      when :inconclusive then render_inconclusive
      else render_passed(success_message)
      end
      outcome
    end

    def render_exit_code(success_message = nil)
      { passed: 0, inconclusive: 3, failed: 1, errored: 1 }.fetch(render(success_message))
    end

    private

    def measured_nothing? = @checks_ran.zero? && !@unchecked.empty?

    # Strict mode fails a check that recorded no failure of its own; say why.
    def render_failed
      return unless @failures.empty?

      emit("Failures:", ["nothing measured, and CHECK_STRICT_INCONCLUSIVE is set " \
                         "(#{@unchecked.size} precondition(s) missing)"])
    end

    def render_inconclusive
      if measured_nothing?
        puts "inconclusive: nothing measured - #{@unchecked.size} precondition(s) missing " \
             "(set CHECK_STRICT_INCONCLUSIVE=1 to treat as failure)"
      else
        puts "inconclusive: #{@checks_ran} check(s) ran, #{@unchecked.size} declared check(s) could not " \
             "(see Not checked above; this is not a pass)"
      end
    end

    def render_passed(success_message)
      return unless success_message
      return puts(success_message) if conclusive?

      puts "#{success_message} (#{@checks_ran} check(s) ran, #{@unchecked.size} check(s) not checked)"
    end

    def emit(header, messages)
      return if messages.empty?

      Kernel.warn header
      messages.each { |message| Kernel.warn "  - #{message}" }
    end
  end
end
