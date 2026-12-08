# frozen_string_literal: true

require_relative "../../support/check_result"
require_relative "../../../lib/master/production_host"

module Deploy
  # Checks the tracked PF ruleset's narrow, documented safety invariants.
  #
  # This is deliberately not a complete pf.conf parser. PF has macros, tables,
  # anchors, translation rules and stateful rule semantics; pretending a few
  # regular expressions understand all of that would produce dangerous
  # confidence. These checks cover only invariants which are explicit in the
  # repository's current policy and leave full syntax validation to pfctl -nf.
  class PfPolicyCheck
    ROOT = File.expand_path("../../../..", __dir__)
    CONFIG = File.join("OPENBSD", "mirror", "etc", "pf.conf")
    Rule = Struct.new(:line, :action, :text, keyword_init: true)

    def self.run(root: ROOT)
      new(root:).run
    end

    def initialize(root: ROOT)
      @root = File.expand_path(root)
    end

    def run
      result = CheckResult.new
      path = File.join(@root, CONFIG)
      source = read_config(path, result)
      return result unless source

      rules = parse_rules(source, result)
      result.checked!

      check_default_deny(rules, result)
      check_unscoped_passes(rules, result)
      check_inbound_scope(rules, result)
      check_ssh_access(source, rules, result)
      result
    rescue SystemCallError, EncodingError => e
      result ||= CheckResult.new
      result.fail("pf_policy: cannot inspect tracked ruleset: #{e.class}: #{e.message}")
      result
    end

    private

    # The default-deny must exist and must precede every pass rule.
    def check_default_deny(rules, result)
      block_index = rules.index { |rule| default_deny?(rule) }
      if block_index.nil?
        result.fail("pf_policy: default-deny 'block log all' (or 'block all') is missing")
      else
        first_pass = rules.index { |rule| rule.action == "pass" }
        if first_pass && block_index > first_pass
          result.fail("pf_policy: default-deny block appears after the first pass rule")
        end
      end
    end

    def check_unscoped_passes(rules, result)
      rules.select { |rule| unscoped_pass?(rule) }.each do |rule|
        result.fail("pf_policy: line #{rule.line} contains unscoped #{rule.text.inspect}")
      end
    end

    def check_inbound_scope(rules, result)
      rules.select { |rule| rule.action == "pass" && rule.text.match?(/\Apass\s+in\b/) }.each do |rule|
        next if rule.text.match?(/\bon\s+\$ext_if\b/)

        result.fail("pf_policy: inbound pass on line #{rule.line} is not scoped to $ext_if")
      end
    end

    # The tracked ruleset is read through a paranoid path walk: no
    # symlinks, no hard links, no escapes, no concurrent mutation.
    def read_config(path, result)
      return nil unless readable_location?(path, result)
      return nil unless safe_parents?(path, result)

      stat = File.lstat(path)
      unless stat.file? && !stat.symlink? && stat.nlink == 1
        result.fail("pf_policy: refuses symlinked, non-regular or hard-linked pf.conf")
        return nil
      end

      read_stable_source(path, result)
    rescue SystemCallError, EncodingError => e
      result.fail("pf_policy: cannot inspect tracked ruleset: #{e.class}: #{e.message}")
      nil
    end

    def readable_location?(path, result)
      unless File.exist?(path) || File.symlink?(path)
        result.fail("pf_policy: tracked OPENBSD/mirror/etc/pf.conf is missing")
        return nil
      end

      root_stat = File.lstat(@root)
      unless root_stat.directory? && !root_stat.symlink?
        result.fail("pf_policy: source root is not a real directory")
        return nil
      end
      unless path.start_with?("#{@root}#{File::SEPARATOR}")
        result.fail("pf_policy: source path escapes root")
        return nil
      end

      true
    end

    def safe_parents?(path, result)
      cursor = @root
      CONFIG.split(File::SEPARATOR)[0...-1].each do |component|
        cursor = File.join(cursor, component)
        stat = File.lstat(cursor)
        unless stat.directory? && !stat.symlink?
          result.fail("pf_policy: parent path is not a real directory")
          return nil
        end
      end

      true
    end

    # Open without following links and confirm the path still names the
    # same regular file after the bytes are read.
    def read_stable_source(path, result)
      flags = File::RDONLY
      flags |= File::NOFOLLOW if File.const_defined?(:NOFOLLOW)
      File.open(path, flags) do |file|
        opened = file.stat
        unless same_regular_file?(File.lstat(path), opened)
          result.fail("pf_policy: pf.conf path changed while opening")
          return nil
        end

        source = file.read.force_encoding(Encoding::UTF_8)
        unless source.valid_encoding?
          result.fail("pf_policy: invalid UTF-8 in pf.conf")
          return nil
        end

        after = File.lstat(path)
        unless same_regular_file?(after, opened) && after.size == opened.size &&
               after.mtime == opened.mtime && after.ctime == opened.ctime
          result.fail("pf_policy: pf.conf changed while reading")
          return nil
        end
        source
      end
    end

    def same_regular_file?(stat, opened)
      stat.file? && !stat.symlink? && stat.dev == opened.dev && stat.ino == opened.ino
    end

    # Preserve source line numbers while joining PF's backslash-continued rules.
    # Only pass/block/match statements are analyzed; other PF grammar is left to
    # pfctl's native parser rather than approximated here.
    def parse_rules(source, result)
      rules = []
      pending = nil
      pending_line = nil

      source.each_line.with_index(1) do |line, number|
        clean = line.sub(/\s+#.*\z/, "").rstrip
        next if clean.strip.empty?

        if clean.end_with?("\\")
          pending_line ||= number
          fragment = clean.delete_suffix("\\").strip
          pending = [pending, fragment].compact.reject(&:empty?).join(" ")
          next
        end

        logical = [pending, clean.strip].compact.reject(&:empty?).join(" ")
        start_line = pending_line || number
        pending = nil
        pending_line = nil
        next unless logical.match?(/\A(?:pass|block|match)\b/)

        rules << Rule.new(line: start_line, action: logical.split(/\s+/, 2).first, text: logical)
      end

      if pending
        result.fail("pf_policy: line #{pending_line} ends with an unfinished PF continuation")
      end
      rules
    end

    def default_deny?(rule)
      rule.action == "block" && rule.text.match?(/\Ablock(?:\s+log)?\s+all(?:\s|\z)/)
    end

    # A pass rule must identify the managed external interface. The one
    # intentional exception is the current ICMP-type allowlist, retained from
    # the tracked policy; broad protocol passes must not slip past the check
    # merely because they do not end with the words "pass all".
    GLOBAL_ICMP_ALLOW = /\Apass\s+inet\s+proto\s+icmp\s+all\s+icmp-type\s+\{\s*echoreq,\s*unreach,\s*timex\s*\}\z/.freeze

    def unscoped_pass?(rule)
      return false unless rule.action == "pass"
      return false if rule.text.match?(/\bon\s+\$ext_if\b/)
      return false if rule.text.match?(GLOBAL_ICMP_ALLOW)

      true
    end

    def check_ssh_access(source, rules, result)
      # PF syntax is validated by pfctl. This source guard protects an operational
      # invariant that must not depend on rule ordering: no dynamic ban table and
      # no global state flush can interfere with the only SSH recovery path.
      executable = source.each_line.map { |line| line.split("#", 2).first }.join
      if executable.match?(/<bruteforce>|\boverload\b|\bflush\s+global\b/i)
        result.fail("pf_policy: dynamic brute-force bans and global state flushes are forbidden")
      end

      ssh_rule = rules.find do |rule|
        rule.action == "pass" &&
          rule.text.match?(/\Apass\s+in\s+quick\s+on\s+\$ext_if\b/) &&
          rule.text.match?(/\bport\s+22\b/)
      end
      unless ssh_rule
        result.fail("pf_policy: explicit quick SSH pass on $ext_if port 22 is required")
        return
      end

      if ssh_rule.text.match?(/\b(?:max-src-|source-track|overload)\b/i)
        result.fail("pf_policy: SSH pass must not have per-source limits or automatic blocking")
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "pf_policy: REFUSED production host" if Master::ProductionHost.detected?
  result = Deploy::PfPolicyCheck.run
  unless result.ok?
    warn result.failures.join("\n")
    exit 1
  end
  puts "pf-policy: tracked ruleset invariants passed"
end
