# frozen_string_literal: true

require "open3"
require "yaml"
require_relative "deploy_inventory"
require_relative "master_release"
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
      selected = select_scope(target, inventory)
      raise ArgumentError, "empty deployment scope" if selected.empty? && target != "openbsd"

      state = plan_state
      report_context(target, selected, state)

      gaps = source_gaps(selected, target, state)
      gaps.concat inventory_gaps(inventory)
      gaps.concat admission_gaps(target, selected, inventory, state)
      gaps.concat inventory.mirror_errors
      gaps.concat standing_gaps
      gaps.each { |gap| @io.puts "deploy0: BLOCKED #{gap}" }
      @io.puts "deploy0: local plan only; no SSH, builds or production changes"
      gaps
    end

    private

    def select_scope(target, inventory)
      case target == "openbsd" ? :mirror : inventory.target_kind(target)
      when :mirror then []
      when :all then inventory.ordered_apps
      when :group then inventory.ordered_apps(group: target)
      when :app then inventory.apps.select { |app| app.name == target }
      else raise ArgumentError, "unknown deployment target: #{target}"
      end
    end

    # Operator config and git identity every admission check is measured against.
    def plan_state
      config = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml"))
      sha = git("rev-parse", "--verify", "HEAD")
      {
        host: config.fetch("meta").fetch("vps"),
        identity: File.expand_path(config.fetch("meta").fetch("ssh_identity_file")),
        sha: sha,
        upstream: git("rev-parse", "--verify", "refs/remotes/origin/main"),
        branch: git("branch", "--show-current"),
        dirty: git("status", "--porcelain=v1", "--untracked-files=all")
      }
    end

    def report_context(target, selected, state)
      dirty = state.fetch(:dirty)
      @io.puts "deploy0: target #{target}", "host0: #{state.fetch(:host)}", "git0: #{state.fetch(:sha)}",
               "git0: cached origin/main #{state.fetch(:upstream)}", "git0: branch #{state.fetch(:branch)}",
               "git0: #{dirty.empty? ? 'clean' : 'dirty'}"
      @io.puts dirty unless dirty.empty?
      selected.each { |app| @io.puts "app0: #{app.name} #{app.deploy_root} #{app.domain}" }
    end

    def source_gaps(selected, target, state)
      gaps = []
      roots = selected.map(&:deploy_root)
      roots << "OPENBSD/mirror" if %w[all openbsd].include?(target)
      roots << "RAILS/__shared" if selected.any? { |app| app.deploy_group == "rails" }
      roots.uniq.each do |path|
        tree = tree_at(state.fetch(:sha), path)
        tree ? @io.puts("source0: #{path} tree #{tree}") : gaps << "#{path}: committed source tree missing or unsafe"
      end
      gaps
    end

    def inventory_gaps(inventory)
      gaps = []
      inventory.apps.group_by(&:port).each do |port, apps|
        gaps << "invalid or shared port #{port}: #{apps.map(&:name).join(', ')}" unless port.between?(1, 65535) && apps.one?
      end
      inventory.apps.group_by(&:domain).each do |domain, apps|
        gaps << "invalid or shared domain #{domain}: #{apps.map(&:name).join(', ')}" unless domain.to_s.match?(/\A[a-z0-9][a-z0-9.-]*[a-z0-9]\z/i) && apps.one?
      end
      gaps
    end

    # Local admission gates: checkout state, SSH identity, workstation CI
    # entrypoints and committed native source for every MASTER app.
    def admission_gaps(target, selected, inventory, state)
      gaps = []
      unless state.fetch(:dirty).empty? && state.fetch(:branch) == "main" && state.fetch(:sha) == state.fetch(:upstream)
        gaps << "checkout must be clean on main at cached origin/main"
      end
      gaps << "configured SSH identity unavailable" unless File.file?(state.fetch(:identity)) && File.readable?(state.fetch(:identity))
      selected.each do |app|
        unless File.executable?(File.join(@root, app.deploy_root, "bin/ci"))
          gaps << "#{app.name}: executable workstation CI entrypoint missing"
        end
      end
      # All targets share the live MASTER checkout. Neither the presence of
      # legacy Rails files nor a complete native source tree proves migration.
      inventory.apps.select { |app| app.deploy_group == "master" }.each do |app|
        missing = MasterRelease::REQUIRED.reject { |path| blob_at(state.fetch(:sha), path) }
        gaps.concat(missing.map { |path| "#{app.name}: committed native source missing or unsafe: #{path}" })
        gaps << "#{app.name}: native web migration and rollback not verified"
      end
      gaps
    end

    # Local planning can never discharge host-side verification duties.
    def standing_gaps
      ["fresh origin/main and target host identity not verified",
       "off-host build, compatible artifacts, transfer and rollback workflow not restored"]
    end

    def blob_at(commit, path)
      entry = git("--literal-pathspecs", "ls-tree", commit, "--", path)
      match = entry.match(/\A100(?:644|755) blob ([0-9a-f]{40,64})\t(.+)\z/)
      match && match[2] == path
    end

    def tree_at(commit, path)
      return unless path.is_a?(String) && path.match?(%r{\A(?:MASTER|RAILS|OPENBSD)/[a-zA-Z0-9_/-]+\z})

      entry = git("--literal-pathspecs", "ls-tree", commit, "--", path)
      match = entry.match(/\A040000 tree ([0-9a-f]{40,64})\t(.+)\z/)
      match[1] if match && match[2] == path
    end

    def git(*args)
      env = { "GIT_OPTIONAL_LOCKS" => "0", "GIT_DIR" => nil, "GIT_WORK_TREE" => nil, "GIT_INDEX_FILE" => nil }
      out, err, status = Open3.capture3(env, "git", "--no-replace-objects", "-C", @root, *args)
      raise ArgumentError, "git #{args.join(' ')}: #{err.strip}" unless status.success?

      out.chomp
    end
  end
end
