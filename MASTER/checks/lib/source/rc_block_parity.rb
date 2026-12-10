# frozen_string_literal: true

require_relative "../../support/check_result"
require_relative "../../../lib/master/production_host"

module Deploy
  # The web app rc.d scripts each carry the same marked block of port-holder
  # shell. rc.d scripts are installed one by one and cannot source a shared
  # file without adding a new path to the host, so the copies stay. This check
  # is what makes keeping them safe: a fix made to one copy and not the others
  # fails here instead of surfacing later as one app that frees its port
  # differently from the rest.
  #
  # Only the text between the markers is compared. Everything else in an rc.d
  # script is allowed to differ, and does: Ruby discovery, comments and
  # per-app environment are each decided per host.
  class RcBlockParity
    ROOT = File.expand_path("../../../..", __dir__)
    RC_DIR = File.join("OPENBSD", "mirror", "etc", "rc.d")
    BEGIN_MARK = "# port holders: begin"
    END_MARK = "# port holders: end"
    MINIMUM = 2

    def self.run(root: ROOT)
      new(root:).run
    end

    def initialize(root: ROOT)
      @root = File.expand_path(root)
    end

    def run
      result = CheckResult.new
      dir = File.join(@root, RC_DIR)
      unless File.directory?(dir) && !File.symlink?(dir)
        result.fail("rc_block_parity: #{RC_DIR} is missing or not a real directory")
        return result
      end

      blocks = collect(dir, result)
      result.checked!(blocks.size)
      compare(blocks, result)
      result
    rescue SystemCallError, EncodingError => e
      result ||= CheckResult.new
      result.fail("rc_block_parity: cannot inspect #{RC_DIR}: #{e.class}: #{e.message}")
      result
    end

    private

    def collect(dir, result)
      blocks = {}
      Dir.children(dir).sort.each do |name|
        path = File.join(dir, name)
        next unless File.file?(path) && !File.symlink?(path)

        source = File.binread(path).force_encoding(Encoding::UTF_8)
        unless source.valid_encoding?
          result.fail("rc_block_parity: #{name} is not valid UTF-8")
          next
        end
        block = extract(name, source, result)
        blocks[name] = block if block
      end
      blocks
    end

    # A script without the begin marker does not take part. One with a
    # malformed pair fails, because a half-marked block would pass silently.
    def extract(name, source, result)
      lines = source.lines
      begins = lines.each_index.select { |i| marker?(lines[i], BEGIN_MARK) }
      ends = lines.each_index.select { |i| marker?(lines[i], END_MARK) }
      return nil if begins.empty? && ends.empty?

      unless begins.size == 1 && ends.size == 1 && begins.first < ends.first
        result.fail("rc_block_parity: #{name} needs exactly one '#{BEGIN_MARK}' before one '#{END_MARK}'")
        return nil
      end

      lines[begins.first..ends.first]
    end

    def marker?(line, mark)
      line.chomp == mark
    end

    def compare(blocks, result)
      if blocks.size < MINIMUM
        result.fail("rc_block_parity: #{blocks.size} rc.d script(s) carry the marked block; " \
                    "at least #{MINIMUM} are needed for parity to mean anything")
        return
      end

      # The majority is the reference, so the message names the script that
      # drifted rather than every script that still agrees with the others.
      reference, members = blocks.group_by { |_, block| block }.max_by { |_, group| group.size }
      reference_name = members.first.first
      blocks.each do |name, block|
        next if block == reference

        line = first_difference(reference, block)
        result.fail("rc_block_parity: rc.d/#{name} port-holders block differs from " \
                    "rc.d/#{reference_name} at block line #{line}")
      end
    end

    def first_difference(left, right)
      longest = [left.size, right.size].max
      (0...longest).find { |i| left[i] != right[i] }.to_i + 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "rc_block_parity: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::RcBlockParity.run
  exit result.render_exit_code("rc-block-parity: marked rc.d blocks agree")
end
