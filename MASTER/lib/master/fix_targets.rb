# frozen_string_literal: true

require_relative "chooser"
require_relative "fix"
require_relative "refinements"
require_relative "repair_journal"

module Master
  # The two choices a repair run needs before it starts: which tree, and which
  # model answers. Both lists stay cheap to build and honest when the host has
  # nothing to offer.
  module FixTargets
    ALL = "all"

    def self.rows(root:, state_dir: nil, leads: false)
      unfinished = unfinished_mission(state_dir)
      Fix::TREES.map do |tree|
        detail, count = detail(root, tree, unfinished, leads: leads)
        Chooser::Row.new(label: tree, detail: detail, value: tree, leads: count)
      end + [Chooser::Row.new(label: ALL, detail: detail(root, ALL, unfinished, leads: leads).first, value: ALL)]
    end

    # Returns the row's text and the lead count when it was measured, so a
    # machine reader gets the number instead of parsing prose.
    def self.detail(root, tree, unfinished, leads: false)
      if unfinished && unfinished[:scope].include?(tree)
        return ["unfinished at #{unfinished[:phase]}, #{age(unfinished[:updated])}", nil]
      end
      return ["every tree, each its own mission", nil] if tree == ALL
      return [count(root, tree), nil] unless leads

      found = lead_count(root, tree)
      return ["#{count(root, tree)}, leads unknown", nil] if found.nil?

      ["#{count(root, tree)}, #{found} leads#{'+' if found >= Refinements::MAX_LEADS}", found]
    end

    # Discovery is the slow part: a tree with thousands of files takes seconds.
    # The listing asks for it only when the operator does.
    def self.lead_count(root, tree)
      Refinements.discover(root: root, paths: [tree], limit: Refinements::MAX_LEADS).size
    rescue StandardError
      nil
    end

    # The last durable checkpoint, when it is not finished. Reading it takes no
    # lease, so a preview can never disturb the mission it describes.
    def self.unfinished_mission(state_dir)
      return nil unless state_dir

      state = RepairJournal.current(base: state_dir)
      return nil unless state.is_a?(Hash) && state["phase"] && state["phase"] != "finished"

      { scope: scope_of(state["args"]), phase: state["phase"], updated: state["updated"] }
    rescue RepairJournal::Error, SystemCallError
      nil
    end

    def self.scope_of(args)
      named = Array(args).map(&:to_s)
      return Fix::TREES if named.empty? || named.include?(ALL)

      named.filter_map { |path| Fix::TREES.find { |tree| path == tree || path.start_with?("#{tree}/") } }.uniq
    end

    def self.age(updated, now: Time.now)
      return "unknown time" unless updated

      seconds = (now - Time.iso8601(updated)).round
      return "just now" if seconds < 60
      return "#{seconds / 60}m ago" if seconds < 3600
      return "#{seconds / 3600}h ago" if seconds < 86_400

      "#{seconds / 86_400}d ago"
    rescue ArgumentError
      "unknown time"
    end

    def self.count(root, tree)
      output, status = ProcessRunner.capture(["git", "-C", root, "ls-files", "--", tree], cwd: root, timeout: 5)
      return "#{output.lines.size} files" if status.zero?

      "#{Dir.glob(File.join(root, tree, "**", "*")).count { |path| File.file?(path) }} files"
    rescue SystemCallError
      "unknown files"
    end

    # Only specs this host can actually run: the configured model, the local
    # models it names, and the ones already installed beside it.
    def self.endpoint_rows(env: ENV, provider: nil, installed: nil)
      specs = [provider&.label, env["MASTER_MODEL"], *env["MASTER_LOCAL_MODELS"].to_s.split(/[,\s]+/)]
      specs.concat(installed || Provider.installed_local_models)
      specs.filter_map { |spec| spec.to_s.strip }.uniq.reject(&:empty?).map do |spec|
        Chooser::Row.new(label: spec, detail: endpoint_detail(spec, env, provider), value: spec)
      end
    end

    def self.endpoint_detail(spec, env, provider)
      return "configured" if (provider.respond_to?(:label) && provider.label == spec) ||
                             env["MASTER_MODEL"].to_s.strip == spec
      return "configured locally" if env["MASTER_LOCAL_MODELS"].to_s.split(/[,\s]+/).include?(spec)

      "installed locally"
    end
  end

  # Asks for the target, then for the model only when the host really offers a
  # choice. Returns [scope, env], or nil when the operator quits.
  class FixSelection
    def initialize(root:, env: ENV, input: $stdin, output: $stdout, provider: nil, installed: nil, state_dir: nil)
      @root = root
      @env = env
      @input = input
      @output = output
      @provider = provider
      @installed = installed
      @state_dir = state_dir
    end

    def choose
      target = ask("repair", FixTargets.rows(root: @root, state_dir: @state_dir))
      return nil unless target

      endpoints = FixTargets.endpoint_rows(env: @env, provider: @provider, installed: @installed)
      return [[target], @env] if endpoints.size < 2

      spec = ask("endpoint", endpoints)
      [[target], spec ? @env.merge("MASTER_MODEL" => spec) : @env]
    end

    private

    def ask(title, rows)
      Chooser.new(title: title, rows: rows, input: @input, output: @output, env: @env).choose
    end
  end
end
