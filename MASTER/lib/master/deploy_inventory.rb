# frozen_string_literal: true

require "yaml"

module Deploy
  class Inventory
    # Rails owns the application inventory; MASTER consumes it for release planning.
    App = Struct.new(:name, :title, :domain, :port, :deploy_script, :deploy_root, :public, :deploy_order, keyword_init: true) do
      def deploy_group = name == "master" ? "master" : deploy_root.to_s.split("/", 2).first.to_s.downcase
    end unless defined?(App)

    attr_reader :root

    def initialize(root:)
      @root = root
    end

    def apps
      @apps ||= load_apps
    end

    def app_names
      apps.map(&:name)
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
        errors << "#{app.name}: relayd health port differs" unless source.match?(%r{^\s*forward to <#{name}> port #{app.port} check http "/up"})
        errors << "#{app.name}: relayd host route missing" unless source.match?(/^\s*match request header "Host" value "#{domain}" forward to <#{name}>/)
        errors
      end
    end

    private

    REQUIRED_APP_KEYS = %w[domain port deploy_script deploy_root].freeze unless defined?(REQUIRED_APP_KEYS)

    # apps.yml is the fleet's source of truth and is edited by hand, so a missing
    # key has to say which app and which key. It used to raise a bare
    # `KeyError: key not found: "deploy_root"` six frames inside a check, which reads
    # as a broken check rather than an incomplete entry — every check that reads the
    # inventory died the same anonymous way.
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
