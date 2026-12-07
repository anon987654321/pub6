# frozen_string_literal: true

require "rbconfig"
require "socket"

module Deploy
  module Environment
    module_function

    def repo_root(from: __dir__)
      # OPENBSD/lib -> OPENBSD -> the repository root.
      File.expand_path("../..", from)
    end

    def on_vps?
      File.file?("/etc/relayd.conf") || ENV["DEPLOY_ASSUME_VPS"] == "1"
    end

    def on_macos?
      RbConfig::CONFIG["host_os"].to_s.include?("darwin")
    end

    def on_openbsd?
      RbConfig::CONFIG["host_os"].to_s.include?("openbsd")
    end

    def tree_kind
      cwd = Dir.pwd
      return :deployed_app if cwd.match?(%r{/home/[^/]+/app\z})
      return :dev_checkout if cwd.include?("/home/dev/pub5") ||
                               File.directory?(File.join(repo_root, "OPENBSD"))
      :local
    end

    def mode
      return :vps_operator if on_vps?
      return :local_contributor if on_macos? || !on_openbsd?

      :openbsd_local
    end

    def port_open?(port, host = "127.0.0.1")
      socket = Socket.tcp(host, port, connect_timeout: 0.2)
      socket.close

      true
    rescue StandardError
      # A closed/refused/timed-out port is the routine, expected negative
      # result this method exists to report -- not worth Master::Ground::
      # Swallow's ledger, which also isn't loaded in this module's standalone
      # callers (bin/vps-state, integrity_check.rb) that never boot the full
      # Master:: namespace. Referencing it here raised NameError and masked
      # the real (harmless) connection-refused underneath it.
      false
    end

    def deployed_app_root(app)
      "/home/#{app}/app"
    end

    def ruby_label
      "#{RbConfig.ruby} (#{RUBY_VERSION})"
    end

    def next_command_for(mode = self.mode)
      case mode
      when :vps_operator
        "zsh OPENBSD/bin/vps-deploy <app>"
      when :local_contributor
        "OPENBSD/bin/check && cd MASTER && bin/check --profile=contributor"
      else
        "OPENBSD/bin/check --profile=full"
      end
    end
  end
end
