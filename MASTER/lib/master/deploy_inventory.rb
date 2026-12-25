# frozen_string_literal: true

require "yaml"

module Deploy
  class Inventory
    # Rails owns the application inventory; MASTER consumes it for release planning.
    App = Struct.new(:name, :title, :domain, :port, :deploy_script, :deploy_root, :public, :deploy_order, keyword_init: true) do
      def deploy_group = name == "master" ? "master" : deploy_root.to_s.split("/", 2).first.to_s.downcase
    end unless defined?(App)

    # Release scopes that change the host itself, not one application.
    HOST_TARGETS = %w[openbsd acme dns dns-prepare dns-topology certificates readiness cutover].freeze

    attr_reader :root

    def initialize(root:)
      @root = root
    end

    def apps
      @apps ||= load_apps
    end

    def group_names
      apps.map(&:deploy_group).reject(&:empty?).uniq.sort
    end

    def apps_for_group(name)
      apps.select { |app| app.deploy_group == name.to_s.downcase }
    end

    def target_kind(target)
      value = target.to_s.downcase
      return :all if value == "all"
      return :app if apps.any? { |app| app.name.casecmp?(value) }
      return :group if group_names.include?(value)

      :unknown
    end

    def ordered_apps(group: nil, degraded: false)
      selected = group ? apps_for_group(group) : apps
      selected.each_with_index.sort_by do |(app, index)|
        master_last = degraded && app.deploy_group == "master" ? 1 : 0
        [master_last, app.deploy_order || (10_000 + index), index]
      end.map(&:first)
    end

    # Check the actual host image, not a second generated app inventory.
    def mirror_errors
      path = File.join(root, "OPENBSD/mirror/etc/relayd.conf")
      return ["relayd mirror missing"] unless File.file?(path)

      source = File.read(path)
      apps.flat_map do |app|
        name = Regexp.escape(app.name)
        domain = Regexp.escape(app.domain)
        errors = []
        errors << "#{app.name}: relayd backend missing" unless source.match?(/^table\s+<#{name}>\s+\{/)
        errors << "#{app.name}: relayd health endpoint differs" unless
          source.match?(%r{^\s*forward to <#{name}> port #{app.port} check http "/up" host "#{domain}" code 200\s*$})
        errors << "#{app.name}: relayd host route missing" unless source.match?(/^\s*pass request header "Host" value "#{domain}" forward to <#{name}>/)
        errors
      end
    end

    private

    REQUIRED_APP_KEYS = %w[domain port deploy_script deploy_root].freeze unless defined?(REQUIRED_APP_KEYS)

    # apps.yml is the fleet's source of truth and is edited by hand, so a missing
    # key names the app and the key; a bare KeyError reads as a broken check.
    # `deployed: false` marks an app that lives in the tree and runs CI but has no
    # host, port lane or rc.d script yet; the deploy inventory is what vm23 serves.
    def load_apps
      path = File.join(root, "RAILS", "apps.yml")

      data = YAML.safe_load(File.read(path))
      deployable = data.fetch("apps").reject { |_name, meta| meta.is_a?(Hash) && meta["deployed"] == false }
      deployable.map { |name, metadata| app_from_yaml(name, metadata) }
    end

    def app_from_yaml(name, metadata)
      missing = REQUIRED_APP_KEYS.reject { |key| metadata.is_a?(Hash) && metadata.key?(key) }
      unless missing.empty?
        raise KeyError, "RAILS/apps.yml: app #{name.inspect} is missing #{missing.join(', ')} " \
                        "(every app needs #{REQUIRED_APP_KEYS.join(', ')})"
      end

      App.new(
        name:,
        title: metadata["title"],
        domain: metadata.fetch("domain"),
        port: metadata.fetch("port").to_i,
        deploy_script: metadata.fetch("deploy_script"),
        deploy_root: metadata.fetch("deploy_root"),
        public: metadata.fetch("public", false),
        deploy_order: metadata["deploy_order"]&.to_i
      )
    end
  end
end

require "open3"
require "yaml"
require_relative "execution"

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
        require_relative "../../tools/rails/operator/release/master_source" unless defined?(MasterSource)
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

require "cgi"
require "digest"
require "fileutils"
require "open3"
require "rbconfig"
require_relative "execution"

module Deploy
  class ReleaseSchedule
    INTERVAL = 3600

    def initialize(root:, state_dir:, env: ENV, io: $stdout)
      @root = File.realpath(root)
      @state_dir = File.expand_path(state_dir)
      @env = env
      @io = io
    end

    def install
      raise ArgumentError, "production host: scheduling prohibited" if Master::ProductionHost.detected?(env: @env)
      raise ArgumentError, "requires an unprivileged macOS login" unless macos_login?

      owned_directory!(@state_dir, 0o077, "schedule state")
      path = File.join(owned_directory!(File.join(Dir.home, "Library", "LaunchAgents"), 0o022, "LaunchAgents directory"), "#{label}.plist")
      File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |file|
        file.write(plist)
        file.flush
        file.fsync
      end
      begin
        command!("/usr/bin/plutil", "-lint", path)
        command!("/bin/launchctl", "bootstrap", "gui/#{Process.euid}", path)
      rescue ArgumentError, SystemCallError
        # launchd would load a plist left here at the next login.
        File.unlink(path)
        raise
      end
      @io.puts "schedule0: every #{interval}s #{label}", "schedule0: log #{log_path}",
               "schedule0: disable: launchctl bootout gui/#{Process.euid}/#{label}"
      path
    rescue Errno::EEXIST
      raise ArgumentError, "schedule already exists; inspect or disable it before reinstalling"
    end

    def label = "no.brgen.master.deploy.#{Digest::SHA256.hexdigest(@root)[0, 12]}"

    def plist
      # Persist no tokens or arbitrary environment variables. Absolute Ruby
      # and its bin directory retain the interpreter selected by the operator.
      ruby = RbConfig.ruby
      path = [File.dirname(ruby), "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"].uniq.join(":")
      args = command_args(ruby)
      <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key><string>#{xml(label)}</string>
          <key>ProgramArguments</key>
          <array>#{args.map { |arg| "<string>#{xml(arg)}</string>" }.join}</array>
          <key>WorkingDirectory</key><string>#{xml(@root)}</string>
          <key>StartInterval</key><integer>#{interval}</integer>
          <key>EnvironmentVariables</key>
          <dict>
            <key>PATH</key><string>#{xml(path)}</string>
            <key>#{schedule_marker}</key><string>1</string>
          </dict>
          <key>StandardOutPath</key><string>#{xml(log_path)}</string>
          <key>StandardErrorPath</key><string>#{xml(log_path)}</string>
        </dict>
        </plist>
      XML
    end

    private

    def macos_login? = RUBY_PLATFORM.include?("darwin") && !Process.euid.zero?

    def owned_directory!(path, forbidden, name)
      FileUtils.mkdir_p(path, mode: 0o700)
      stat = File.lstat(path)
      raise ArgumentError, "unsafe #{name}" unless stat.directory? && stat.uid == Process.euid && (stat.mode & forbidden).zero?

      path
    end

    def interval = INTERVAL
    def command_args(ruby) = [ruby, File.join(@root, "MASTER/bin/master"), "deploy", "all", "--follow"]
    def schedule_marker = "MASTER_DEPLOY_SCHEDULED"
    def log_path = File.join(@state_dir, "deploy.log")

    def xml(value) = CGI.escapeHTML(value)

    def command!(*args)
      output, status = Open3.capture2e(*args)
      raise ArgumentError, "#{args.first}: #{output.strip}" unless status.success?
    end
  end
end
