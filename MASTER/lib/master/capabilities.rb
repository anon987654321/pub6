# frozen_string_literal: true

require "tmpdir"
require_relative "sandbox"

module Master
  # What this host can exercise, observed once and reported by name.
  #
  # A check that needs a tool the checkout does not own asks here first. An
  # absent dependency then becomes a named skip the receipt prints, never a
  # failure and never a hang. Verification accepts those skips only when this
  # module declares them, so an unexplained skip still fails.
  module Capabilities
    SKIP_PREFIX = "capability"

    # name => observation. Each probe answers with what Sandbox already knows
    # about the host; nothing here provisions or installs.
    PROBES = {
      "zsh" => -> { Sandbox.executable?("zsh") },
      "ksh" => -> { Sandbox.executable?("ksh") },
      "vips" => -> { Sandbox.image_probe.start_with?("libvips ") },
      # Names that differ only in case must stay distinct, as on Linux and OpenBSD; APFS folds them.
      "case_sensitive_fs" => -> { Dir.mktmpdir { |dir| File.write(File.join(dir, "caseprobe"), "x"); !File.exist?(File.join(dir, "CASEPROBE")) } },
      "unprivileged_user" => -> { !Process.euid.zero? }
    }.freeze

    module_function

    def names = PROBES.keys

    def available?(name)
      probe = PROBES.fetch(name.to_s) { raise ArgumentError, "unknown capability: #{name}" }
      @observed ||= {}
      @observed[name.to_s] = probe.call unless @observed.key?(name.to_s)
      @observed[name.to_s]
    end

    def missing(names) = names.reject { |name| available?(name) }

    def record_skip(names)
      @skips ||= Hash.new(0)
      names.each { |name| @skips[name.to_s] += 1 }
    end

    def skips = @skips || {}

    # The one line verification reads; absent when nothing was skipped.
    def skip_line
      return nil if skips.empty?

      "#{SKIP_PREFIX}-skips: #{skips.values.sum} #{skips.keys.sort.join(',')}"
    end

    def report(io: $stdout)
      line = skip_line
      io.puts(line) if line
    end

    # Probes are memoized per process; the suite clears them between tests.
    def reset!
      @observed = nil
    end

    # Receipt bookkeeping: a test that exercises skipping restores the count
    # it found, so the suite reports only the skips that really happened.
    def restore_skips(counts)
      @skips = counts.empty? ? nil : Hash.new(0).merge(counts)
    end
  end
end
