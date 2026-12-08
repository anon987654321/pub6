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
      selected = case target == "openbsd" ? :mirror : inventory.target_kind(target)
                 when :mirror then []
                 when :all then inventory.ordered_apps
                 when :group then inventory.ordered_apps(group: target)
                 when :app then inventory.apps.select { |app| app.name == target }
                 else raise ArgumentError, "unknown deployment target: #{target}"
                 end
      raise ArgumentError, "empty deployment scope" if selected.empty? && target != "openbsd"

      config = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml"))
      host = config.fetch("meta").fetch("vps")
      identity = File.expand_path(config.fetch("meta").fetch("ssh_identity_file"))
      sha = git("rev-parse", "--verify", "HEAD")
      upstream = git("rev-parse", "--verify", "refs/remotes/origin/main")
      branch = git("branch", "--show-current")
      dirty = git("status", "--porcelain=v1", "--untracked-files=all")
      @io.puts "deploy0: target #{target}", "host0: #{host}", "git0: #{sha}",
               "git0: cached origin/main #{upstream}", "git0: branch #{branch}",
               "git0: #{dirty.empty? ? 'clean' : 'dirty'}"
      @io.puts dirty unless dirty.empty?
      selected.each do |app|
        @io.puts "app0: #{app.name} #{app.deploy_root} #{app.domain}"
      end

      gaps = []
      roots = selected.map(&:deploy_root)
      roots << "OPENBSD/mirror" if %w[all openbsd].include?(target)
      roots << "RAILS/__shared" if selected.any? { |app| app.deploy_group == "rails" }
      roots.uniq.each do |path|
        tree = tree_at(sha, path)
        if tree
          @io.puts "source0: #{path} tree #{tree}"
        else
          gaps << "#{path}: committed source tree missing or unsafe"
        end
      end
      inventory.apps.group_by(&:port).each do |port, apps|
        gaps << "invalid or shared port #{port}: #{apps.map(&:name).join(', ')}" unless port.between?(1, 65535) && apps.one?
      end
      inventory.apps.group_by(&:domain).each do |domain, apps|
        gaps << "invalid or shared domain #{domain}: #{apps.map(&:name).join(', ')}" unless domain.to_s.match?(/\A[a-z0-9][a-z0-9.-]*[a-z0-9]\z/i) && apps.one?
      end
      gaps << "checkout must be clean on main at cached origin/main" unless dirty.empty? && branch == "main" && sha == upstream
      gaps << "configured SSH identity unavailable" unless File.file?(identity) && File.readable?(identity)
      selected.each do |app|
        if !File.executable?(File.join(@root, app.deploy_root, "bin/ci"))
          gaps << "#{app.name}: executable workstation CI entrypoint missing"
        end
      end
      # All targets share the live MASTER checkout. Neither the presence of
      # legacy Rails files nor a complete native source tree proves migration.
      inventory.apps.select { |app| app.deploy_group == "master" }.each do |app|
        missing = MasterRelease::REQUIRED.reject { |path| blob_at(sha, path) }
        gaps.concat(missing.map { |path| "#{app.name}: committed native source missing or unsafe: #{path}" })
        gaps << "#{app.name}: native web migration and rollback not verified"
      end
      gaps.concat(inventory.mirror_errors)
      gaps << "fresh origin/main and target host identity not verified"
      # Rails apps release one at a time through RailsRelease, which builds,
      # boots, admits, locks and rolls back; nothing else has such a path yet.
      rails, other = selected.partition { |app| app.deploy_group == "rails" }
      rails.each { |app| @io.puts "release0: #{app.name} releases only through: master deploy #{app.name} --release" }
      gaps << "off-host build, transfer and rollback workflow not restored for #{other.map(&:name).join(', ')}" if other.any?
      gaps << "OPENBSD mirror apply workflow not restored" if %w[all openbsd].include?(target)
      gaps.each { |gap| @io.puts "deploy0: BLOCKED #{gap}" }
      @io.puts "deploy0: local plan only; no SSH, builds or production changes"
      gaps
    end

    private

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
