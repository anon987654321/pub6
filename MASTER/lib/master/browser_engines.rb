# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "rbconfig"
require "tmpdir"
require "rubygems/package"
require "zlib"
require_relative "production_host"
require_relative "process_runner"

module Master
  # Explicit, user-owned installation. No network during ordinary discovery.
  class BrowserEngines
    RELEASES = {
      "lightpanda" => ["lightpanda-io/browser", "1.0.7", {
        "aarch64-linux" => [74813512, "ab128c4ee3e4892781be117f0c1efe7ba00b71922fd12e507568ab4f48610511"],
        "aarch64-macos" => [91824616, "5dd68481f143d373bde21e1d7c567b39e36d962ed8acddf95f6992cfceafbbbc"],
        "x86_64-linux" => [77473096, "955491863b0eec8c92a2093697205d331a8944174965ba3f772c67492e3a4d16"],
        "x86_64-macos" => [95654961, "05ba7d318741790d641da23f942c8e1ed8ddf5e4e4c29888584d39d6c2e4877c"]
      }],
      "obscura" => ["h4ckf0r0day/obscura", "v0.2.8", {
        "aarch64-linux" => [70227002, "8992da970524571f6d41973b66f0f868098db78078e9268118e2d903608a905f"],
        "aarch64-macos" => [67900088, "399c1359e164a15818af3fc7b4d6831b2ad1ee9b43151e60f30881db96b03736"],
        "x86_64-linux" => [72326697, "f651a7f478affbc386d2b1a64b8583893b7d81760fb00de7b1ce75a7f8c244ec"],
        "x86_64-macos" => [70121418, "f17d82c2f1389126e327f9eaf4b7952499fd28cf0e3000814eee025462323dbe"]
      }]
    }.freeze
    MAX_UNPACKED = 300 * 1024 * 1024

    def initialize(env: ENV, io: $stdout, runner: ProcessRunner, platform: nil)
      @env, @io, @runner = env, io, runner
      @platform = platform || host_platform
      @root = File.expand_path("master/browsers", env.fetch("XDG_DATA_HOME", File.join(Dir.home, ".local/share")))
    end

    def run(args)
      return outcome("REFUSED", "browser preparation prohibited on production") if ProductionHost.detected?(env: @env)
      action, *names = args
      names = RELEASES.keys if names.empty?
      unless %w[plan prepare verify].include?(action) && (names - RELEASES.keys).empty?
        return outcome("REFUSED", "usage: master browsers plan|prepare|verify [lightpanda] [obscura]")
      end
      return outcome("REFUSED", "run browser preparation as an unprivileged user") if action == "prepare" && Process.euid.zero?

      ready = names.uniq.map do |name|
        spec = asset(name)
        path = action == "prepare" ? install(name, spec) : resolve(name)
        @io.puts("browser0: #{name} #{spec[:tag]} #{path || "not installed"}")
        @io.puts("browser0: #{spec[:url]} sha256=#{spec[:sha]} bytes=#{spec[:size]}") if action == "plan"
        path
      end
      return outcome("PASS", "pinned browser plan; no downloads") if action == "plan"

      outcome(ready.all? ? "PASS" : "INCONCLUSIVE", ready.all? ? "browser paths ready; managed integrity checked, overrides operator-trusted; execution and isolation separate" : "browser binaries missing or invalid")
    rescue ArgumentError, SystemCallError, IOError, Zlib::Error, Gem::Package::TarInvalidError => e
      outcome("INCONCLUSIVE", e.message)
    end

    # An explicit operator path wins. Managed installs must match their receipt.
    def resolve(name)
      return if ProductionHost.detected?(env: @env)

      override = @env["MASTER_#{name.upcase}_BIN"]
      return executable(override) if override && !override.empty?

      spec = asset(name)
      dir = destination(name, spec)
      return unless private_directory?(@root) && private_directory?(dir)

      receipt = File.join(dir, "receipt.json")
      return unless private_file?(receipt) && File.size(receipt) <= 8192

      data = JSON.parse(File.read(receipt))
      return unless data["archive_sha256"] == spec[:sha] && data["files"].is_a?(Hash)
      return unless data["files"].keys.sort == members(name).sort
      return unless name != "lightpanda" || data["files"][name] == spec[:sha]

      return unless data["files"].all? do |entry, sha|
        file = File.join(dir, entry)
        private_file?(file) && File.executable?(file) && File.size(file) <= MAX_UNPACKED &&
          Digest::SHA256.file(file).hexdigest == sha
      end

      executable(File.join(dir, name))
    rescue ArgumentError, KeyError, SystemCallError, JSON::ParserError
      nil
    end

    private

    def host_platform
      os = RbConfig::CONFIG.fetch("host_os")
      cpu = RbConfig::CONFIG.fetch("host_cpu")
      os = os.include?("darwin") ? "macos" : os.include?("linux") ? "linux" : nil
      cpu = "aarch64" if cpu == "arm64"
      "#{cpu}-#{os}" if os
    end

    def asset(name)
      repo, tag, assets = RELEASES.fetch(name)
      size, sha = assets.fetch(@platform) { raise ArgumentError, "no pinned #{name} release for #{@platform || "this OS"}" }
      file = "#{name}-#{@platform}#{".tar.gz" if name == "obscura"}"
      { tag: tag, size: size, sha: sha, url: "https://github.com/#{repo}/releases/download/#{tag}/#{file}" }
    end

    def destination(name, spec) = File.join(@root, "#{name}-#{spec[:tag]}-#{@platform}")
    def members(name) = name == "obscura" ? %w[obscura obscura-worker] : [name]

    def executable(path)
      File.realpath(path) if path.to_s.start_with?("/") && File.file?(path) && File.executable?(path)
    end

    def private_directory?(path)
      File.directory?(path) && File.realpath(path) == path && File.stat(path).uid == Process.euid &&
        (File.stat(path).mode & 0o077).zero?
    end

    def private_file?(path)
      File.file?(path) && File.realpath(path) == path && File.stat(path).uid == Process.euid &&
        (File.stat(path).mode & 0o077).zero?
    end

    def install(name, spec)
      override = @env["MASTER_#{name.upcase}_BIN"].to_s
      return resolve(name) || raise(IOError, "invalid explicit #{name} executable") unless override.empty?

      FileUtils.mkdir_p(@root, mode: 0o700)
      raise IOError, "browser store must be a private real directory" unless private_directory?(@root)

      File.open(File.join(@root, ".install.lock"), File::RDWR | File::CREAT | File::NOFOLLOW, 0o600) do |lock|
        raise IOError, "browser installation already active" unless lock.flock(File::LOCK_EX | File::LOCK_NB)
        installed = resolve(name)
        return installed if installed

        target = destination(name, spec)
        raise IOError, "invalid existing installation; inspect and remove #{target} explicitly" if File.exist?(target) || File.symlink?(target)

        Dir.mktmpdir("install-", @root) do |dir|
          archive = File.join(dir, "download")
          download(spec, archive, dir)
          payload = File.join(dir, "payload")
          Dir.mkdir(payload, 0o700)
          unpack(name, archive, payload)
          files = members(name).to_h { |entry| [entry, Digest::SHA256.file(File.join(payload, entry)).hexdigest] }
          File.write(File.join(payload, "receipt.json"), JSON.generate(archive_sha256: spec[:sha], files: files), perm: 0o600)
          File.rename(payload, target)
        end
        resolve(name) || raise(IOError, "installed #{name} failed integrity check")
      end
    end

    def download(spec, archive, dir)
      @io.puts("browser0: downloading #{spec[:size]} bytes from pinned release")
      argv = ["env", "-i", "HOME=#{dir}", "PATH=/usr/local/bin:/usr/bin:/bin", "curl", "--disable",
              "--fail", "--silent", "--show-error", "--location", "--proto", "=https", "--proto-redir", "=https",
              "--noproxy", "*", "--max-redirs", "4", "--connect-timeout", "10", "--max-time", "180",
              "--max-filesize", spec[:size].to_s, "--output", archive, spec[:url]]
      _, status = @runner.capture(argv, cwd: dir, timeout: 190)
      unless status.zero? && File.file?(archive) && File.size(archive) == spec[:size] &&
             Digest::SHA256.file(archive).hexdigest == spec[:sha]
        raise IOError, "release download failed size or SHA-256 verification"
      end
    end

    def unpack(name, archive, payload)
      if name == "lightpanda"
        File.rename(archive, File.join(payload, name))
      else
        unpack_obscura(archive, payload)
      end
      members(name).each { |entry| File.chmod(0o700, File.join(payload, entry)) }
    end

    def unpack_obscura(archive, payload)
      seen = []
      total = 0
      Zlib::GzipReader.open(archive) do |gzip|
        Gem::Package::TarReader.new(gzip) do |tar|
          tar.each do |entry|
            name = entry.full_name
            total += entry.header.size
            unless entry.file? && members("obscura").include?(name) && !seen.include?(name) && total <= MAX_UNPACKED
              raise IOError, "unexpected or oversized Obscura archive member"
            end

            File.open(File.join(payload, name), File::WRONLY | File::CREAT | File::EXCL, 0o600) do |out|
              while (chunk = entry.read(65_536)) && !chunk.empty?
                out.write(chunk)
              end
            end
            seen << name
          end
        end
      end
      raise IOError, "incomplete Obscura archive" unless seen.sort == members("obscura").sort
    end

    def outcome(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
