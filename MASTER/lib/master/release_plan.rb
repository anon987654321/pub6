# frozen_string_literal: true

require "open3"
require "yaml"
require_relative "deploy_inventory"
require_relative "../../tools/rails/operator/release/master_source"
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
      config = YAML.safe_load_file(File.join(@root, "MASTER/data/operator.yml"))
      state = git_state
      report_state(selected, target, config, state)
      gaps = source_tree_gaps(selected, target, state) +
             inventory_gaps(inventory) +
             checkout_gaps(config, state) +
             app_gaps(inventory, selected, state, target, config)
      gaps.each { |gap| @io.puts "deploy0: BLOCKED #{gap}" }
      @io.puts "deploy0: local plan only; no SSH, builds or production changes"
      gaps
    end

    private

    def select_apps(inventory, target)
      selected = case Inventory::HOST_TARGETS.include?(target) ? :mirror : inventory.target_kind(target)
                 when :mirror then []
                 when :all then inventory.ordered_apps
                 when :group then inventory.ordered_apps(group: target)
                 when :app then inventory.apps.select { |app| app.name == target }
                 else raise ArgumentError, "unknown deployment target: #{target}"
                 end
      raise ArgumentError, "empty deployment scope" if selected.empty? && !Inventory::HOST_TARGETS.include?(target)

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

    def report_state(selected, target, config, state)
      @io.puts "deploy0: target #{target}", "host0: #{config.fetch('meta').fetch('vps')}",
               "git0: #{state[:sha]}", "git0: cached origin/main #{state[:upstream]}",
               "git0: branch #{state[:branch]}", "git0: #{state[:dirty].empty? ? 'clean' : 'dirty'}"
      @io.puts state[:dirty] unless state[:dirty].empty?
      selected.each { |app| @io.puts "app0: #{app.name} #{app.deploy_root} #{app.domain}" }
    end

    def source_tree_gaps(selected, target, state)
      roots = selected.map(&:deploy_root)
      roots << "OPENBSD/mirror" if ["all", *Inventory::HOST_TARGETS].include?(target)
      roots << "RAILS/__shared" if selected.any? { |app| app.deploy_group == "rails" }
      roots.uniq.filter_map do |path|
        tree = tree_at(state[:sha], path)
        if tree
          @io.puts "source0: #{path} tree #{tree}"
          nil
        else
          "#{path}: committed source tree missing or unsafe"
        end
      end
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

    def checkout_gaps(config, state)
      identity = File.expand_path(config.fetch("meta").fetch("ssh_identity_file"))
      gaps = []
      gaps << "checkout must be clean on main at cached origin/main" unless state[:dirty].empty? && state[:branch] == "main" && state[:sha] == state[:upstream]
      gaps << "configured SSH identity unavailable" unless File.file?(identity) && File.readable?(identity)
      gaps
    end

    def app_gaps(inventory, selected, state, target, config)
      gaps = selected.filter_map do |app|
        "#{app.name}: executable workstation CI entrypoint missing" unless File.executable?(File.join(@root, app.deploy_root, "bin/ci"))
      end
      # All targets share the live MASTER checkout, so its native source must be whole.
      inventory.apps.select { |app| app.deploy_group == "master" }.each do |app|
        missing = MasterSource::REQUIRED.reject { |path| blob_at(state[:sha], path) }
        gaps.concat(missing.map { |path| "#{app.name}: committed native source missing or unsafe: #{path}" })
      end
      gaps.concat(inventory.mirror_errors)
      gaps << "target host identity not verified" unless host_identity_verified?(config)
      # Each app releases alone: RailsRelease for Rails apps, MasterWebRelease
      # for MASTER's face. Both build off-host, admit, lock and roll back.
      releasable, other = selected.partition { |app| %w[rails master].include?(app.deploy_group) }
      releasable.each { |app| @io.puts "release0: #{app.name} releases only through: master deploy #{app.name} --release" }
      gaps << "off-host build, transfer and rollback workflow not restored for #{other.map(&:name).join(', ')}" if other.any?
      gaps << "OPENBSD live admission and detached rollback not verified; network, privilege and DNS changes remain blocked" if %w[all openbsd].include?(target) && !openbsd_admission_verified?
      gaps << "ACME staging requires known installed preimage and native config validation; issuance separate" if target == "acme"
      gaps << "DNS release requires existing signed zone, unchanged admitted topology and authenticated baseline; one changed zone per transaction" if target == "dns"
      gaps << "DNS first-use requires authenticated negative parent DS and explicit negative answers from both authorities" if target == "dns-prepare"
      gaps << "DNS topology requires prepared signed sources, known NSD preimage and explicit retirement approval" if target == "dns-topology"
      gaps << "Certificate admission requires pinned NSD/ACME/httpd, DNSSEC, authenticated addresses and external HTTP-01 proof; no relayd restart" if target == "certificates"
      gaps << "Live readiness requires read-only SSH and external DNS; no release performed" if target == "readiness"
      gaps << "Cutover requires all DNS and certificate gates, off-host builds, known app and relayd preimages; explicit migration authorization" if target == "cutover"
      gaps
    end

    def host_identity_verified?(config)
      meta = config.fetch("meta")
      # A config without a hostname has nothing to verify against: fail closed
      # to "not verified" instead of crashing the plan on its gap report.
      hosts_to_check = [meta["hostname"]].compact
      vps = meta.fetch("vps").to_s
      hosts_to_check << vps.split("@").last if vps.include?("@")
      return false if hosts_to_check.empty? || hosts_to_check.any?(&:empty?)
      known_hosts = File.expand_path("~/.ssh/known_hosts")
      return false unless File.file?(known_hosts)
      known_content = File.read(known_hosts)
      hosts_to_check.any? { |h| known_content.include?(h) }
    end

    def openbsd_admission_verified?
      mirror = File.join(@root, "OPENBSD/mirror")
      return false unless File.directory?(mirror)
      etc = File.join(mirror, "etc")
      required = %w[
        rc.conf.local rc.d/brgen rc.d/master ssh/sshd_config
        pf.conf httpd.conf relayd.conf acme-client.conf
      ]
      required.all? { |path| File.file?(File.join(etc, path)) }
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
