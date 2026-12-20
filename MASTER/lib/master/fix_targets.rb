# frozen_string_literal: true

require_relative "chooser"
require_relative "fix"

module Master
  # The two choices a repair run needs before it starts: which tree, and which
  # model answers. Both lists stay cheap to build and honest when the host has
  # nothing to offer.
  module FixTargets
    ALL = "all"

    def self.rows(root:)
      Fix::TREES.map { |tree| Chooser::Row.new(label: tree, detail: count(root, tree), value: tree) } +
        [Chooser::Row.new(label: ALL, detail: "every tree, each its own mission", value: ALL)]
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
    def initialize(root:, env: ENV, input: $stdin, output: $stdout, provider: nil, installed: nil)
      @root = root
      @env = env
      @input = input
      @output = output
      @provider = provider
      @installed = installed
    end

    def choose
      target = ask("repair", FixTargets.rows(root: @root))
      return nil unless target

      endpoints = FixTargets.endpoint_rows(env: @env, provider: @provider, installed: @installed)
      return [target, @env] if endpoints.size < 2

      spec = ask("endpoint", endpoints)
      spec ? [target, @env.merge("MASTER_MODEL" => spec)] : [target, @env]
    end

    private

    def ask(title, rows)
      Chooser.new(title: title, rows: rows, input: @input, output: @output, env: @env).choose
    end
  end
end
