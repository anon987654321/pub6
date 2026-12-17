# frozen_string_literal: true

require "cgi"
require "digest"
require "fileutils"
require "open3"
require "rbconfig"
require_relative "production_host"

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
