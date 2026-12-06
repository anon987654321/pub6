# frozen_string_literal: true

# Files that declare no module or class, measured as advisory structure.
#
# MASTER/tools/dilla/lib/engine is 76 of 79 files with no namespace — 863 methods on
# Object. In a flat namespace a call and its definition need not share a file,
# or live in any committed file, and nothing fails at load, because there is no
# import to fail. A module boundary answers for free the question that tree
# needs a bespoke test to ask.
#
#   ruby MASTER/tools/namespace_ratchet.rb
#   ruby MASTER/tools/namespace_ratchet.rb --ratchet
#
# The historical ceiling remains available for an explicit strict audit.
# Ordinary repair should not restructure code merely to satisfy a count.

require "yaml"
require "json"

module Operator
  module NamespaceRatchet
    SPINE = File.expand_path("../../data/spine.yml", __dir__)
    ROOT = File.expand_path("../../..", __dir__)

    module_function

    # Matched against the repository-relative path, so a checkout or export
    # under /tmp/ is counted; only vendor, node_modules, .git and tmp trees
    # inside it are skipped.
    SKIPPED = %r{(?:\A|/)(?:vendor|node_modules|\.git|tmp)/}

    def flat_files(dir, root: ROOT)
      Dir.glob(File.join(root, dir, "**", "*.rb"))
         .reject { |path| path.delete_prefix("#{root}/").match?(SKIPPED) }
         .reject { |path| File.read(path).match?(/^\s*(module|class)\s+[A-Z]/) }
    end

    def ceilings
      raise "namespace ratchet spine missing: #{SPINE}" unless File.file?(SPINE)

      spine = YAML.safe_load_file(SPINE).fetch("spine")
      ceilings = spine.fetch("namespace_ceilings")
      raise "namespace ratchet ceilings missing or empty" unless ceilings.is_a?(Hash) && !ceilings.empty?

      ceilings
    end

    def measure = ceilings.keys.to_h { |dir| [dir, flat_files(dir).size] }

    def run(ratchet: false, json: false, strict: ENV["MASTER_STRICT_RATCHETS"] == "1")
      recorded = ceilings
      actual = measure
      over = actual.select { |dir, count| count > recorded[dir] }
      under = actual.select { |dir, count| count < recorded[dir] }

      if json
        puts JSON.pretty_generate(recorded:, actual:)
        return over.any? && strict ? 1 : 0
      end

      actual.each { |dir, count| puts format("  %-34s %3d flat file(s), ceiling %d", dir, count, recorded[dir]) }
      return record(actual) if ratchet && under.any? && over.empty?

      report(over, under, strict: strict || ratchet)
    end

    def record(actual)
      source = File.read(SPINE)
      block = "  namespace_ceilings:\n" + actual.sort_by(&:first).map { |dir, count| "    #{dir}: #{count}\n" }.join
      replacement = "#{block}\n"
      if source.match?(/^  namespace_ceilings:\n/)
        source = source.sub(/^  namespace_ceilings:\n(?:    [^\n]+\n)*/, replacement)
      else
        source = source.sub(/^spine:\n/, "spine:\n#{replacement}")
      end
      File.write(SPINE, source)
      puts "namespace_ratchet: recorded #{actual.values.sum} as the new low"
      0
    end

    def report(over, under, strict: false)
      over.each { |dir, count| puts "namespace_ratchet: #{dir} rose to #{count} - a new file without a module" }
      under.each { |dir, count| puts "namespace_ratchet: #{dir} is #{count}, below its ceiling - run --ratchet" }
      over.any? && strict ? 1 : 0
    end
  end
end

if $PROGRAM_NAME == __FILE__
  exit Operator::NamespaceRatchet.run(
    ratchet: ARGV.include?("--ratchet"), json: ARGV.include?("--json"),
    strict: ARGV.include?("--strict") || ENV["MASTER_STRICT_RATCHETS"] == "1",
  )
end
