# frozen_string_literal: true

require "open3"
require "yaml"
require_relative "../../../OPENBSD/lib/deploy_inventory"
require_relative "production_host"

module Deploy
  # Local admission only. Never contacts or changes the production host.
  class ReleasePlan
    def initialize(root:, io: $stdout)
      @root = root
      @io = io
    end

    def run(target)
      raise ArgumentError, "production host: release preparation prohibited" if Master::ProductionHost.detected?

      inventory = Inventory.new(root: @root)
      target = target.to_s.downcase
      selected = select_apps(inventory, target)
      config = YAML.safe_load_file(File.join(@root, "OPENBSD/data/operator.yml"))
      state = git_state
      report_state(inventory, selected, target, config, state)
      gaps = admission_gaps(inventory, selected, config, state)
      gaps.each { |gap| @io.puts "deploy0: BLOCKED #{gap}" }
      @io.puts "deploy0: local plan only; no SSH, builds or production changes"
      gaps
    end

    private

    def select_apps(inventory, target)
      selected = case inventory.target_kind(target)
                 when :all then inventory.ordered_apps
                 when :group then inventory.ordered_apps(group: target)
                 when :app then inventory.apps.select { |app| app.name == target }
                 else raise ArgumentError, "unknown deployment target: #{target}"
                 end
      raise ArgumentError, "empty deployment scope" if selected.empty?

      selected
    end

    def git_state
      {
        sha: git("rev-parse", "--verify", "HEAD"),
        upstream: git("rev-parse", "--verify", "refs/remotes/origin/main"),
        branch: git("branch", "--show-current"),
        dirty: git("status", "--porcelain=v1", "--untracked-files=all")
      }
    end

    def report_state(inventory, selected, target, config, state)
      @io.puts "deploy0: target #{target}",
               "host0: #{config.fetch('meta').fetch('vps')}",
               "git0: #{state[:sha]}",
               "git0: cached origin/main #{state[:upstream]}",
               "git0: branch #{state[:branch]}",
               "git0: #{state[:dirty].empty? ? 'clean' : 'dirty'}"
      @io.puts state[:dirty] unless state[:dirty].empty?
      selected.each { |app| @io.puts "app0: #{app.name} #{app.deploy_root} #{app.domain}" }
    end

    def admission_gaps(inventory, selected, config, state)
      identity = File.expand_path(config.fetch("meta").fetch("ssh_identity_file"))
      gaps = []
      gaps << "checkout must be clean on main at cached origin/main" unless state[:dirty].empty? && state[:branch] == "main" && state[:sha] == state[:upstream]
      gaps << "configured SSH identity unavailable" unless File.file?(identity) && File.readable?(identity)
      selected.each do |app|
        if app.deploy_group == "rails" && !File.executable?(File.join(@root, app.deploy_root, "bin/ci"))
          gaps << "#{app.name}: executable workstation CI entrypoint missing"
        end
      end
      # All targets share the live MASTER checkout, including Rails-only releases.
      inventory.apps.select { |app| app.deploy_group == "master" }.each do |app|
        unless File.file?(File.join(@root, app.deploy_root, "config/application.rb"))
          gaps << "#{app.name}: native web migration and rollback not verified"
        end
      end
      gaps << "fresh origin/main and target host identity not verified"
      gaps << "off-host build, compatible artifacts, transfer and rollback workflow not restored"
      gaps
    end

    def git(*args)
      out, err, status = Open3.capture3({ "GIT_OPTIONAL_LOCKS" => "0" }, "git", "-C", @root, *args)
      raise ArgumentError, "git #{args.join(' ')}: #{err.strip}" unless status.success?

      out.chomp
    end
  end
end
