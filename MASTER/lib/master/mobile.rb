# frozen_string_literal: true

require "rbconfig"

module Master
  # A foreground launcher owned by the operator. No boot service, daemon,
  # wake lock, package installation or background inference.
  module Mobile
    module_function

    def run(args, root:, env:, io:)
      return result("REFUSED", "mobile setup is prohibited on production") if ProductionHost.detected?(env: env)
      return result("REFUSED", "native launcher requires Android Termux; use the web face on iOS") unless Voice.termux?(env)
      return result("REFUSED", "usage: master mobile [--install-widget | --remove-widget]") unless
        [[], ["--install-widget"], ["--remove-widget"]].include?(args)

      home = env.fetch("HOME")
      raise ArgumentError, "HOME must be an absolute path" unless home.start_with?("/")
      home = File.realpath(home)
      directory = File.join(home, ".shortcuts")
      path = File.join(directory, "MASTER")
      return inspect_capabilities(path, env, io) if args.empty?

      source = launcher(root)
      return install_widget(directory, path, source) if args == ["--install-widget"]

      remove_widget(directory, path, source)
    rescue Errno::EEXIST
      result("REFUSED", "shortcut already exists; left unchanged")
    rescue ArgumentError, KeyError, SystemCallError, IOError => error
      result("INCONCLUSIVE", error.message)
    end

    def inspect_capabilities(path, env, io)
      Log.out("mobile", "Termux foreground; no background service", io: io)
      Log.out("mobile", "speech #{Voice.on_path?('termux-tts-speak', env) ? 'available; opt in with /tts' : 'unavailable'}", io: io)
      Log.out("mobile", "microphone #{Voice.microphone(env) || 'unavailable'}", io: io)
      Log.out("mobile", "widget #{File.file?(path) && !File.symlink?(path) ? 'shortcut exists' : 'not installed'}", io: io)
      Log.out("mobile", "parser #{parser_state}", io: io)
      result("PASS", "mobile capabilities inspected; Android widget and permissions unverified")
    end

    # The boot attempt either loaded nokogiri or left it absent; the device
    # installer is the sanctioned way to complete the parser and image stack.
    def parser_state
      return "absent; tools/device/termux_install.sh completes browse and photo-review" unless defined?(Nokogiri)

      ParserBinding.broken? ? "broken; libxml2 mismatch, reinstall nokogiri" : "ready"
    end

    def install_widget(directory, path, source)
      Dir.mkdir(directory, 0o700) unless File.exist?(directory) || File.symlink?(directory)
      validate_directory(directory)
      File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o700) { |file| file.write(source) }
      result("PASS", "created #{path}; add or refresh Termux:Widget on your home screen")
    end

    def remove_widget(directory, path, source)
      validate_directory(directory)
      original = File.lstat(path)
      return result("REFUSED", "shortcut is not the owned, unchanged MASTER launcher") unless original.file? && original.uid == Process.euid && original.size == source.bytesize

      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        stat = file.stat
        return result("REFUSED", "shortcut changed; left untouched") unless
          stat.file? && stat.uid == Process.euid && stat.ino == original.ino && stat.dev == original.dev && file.read(source.bytesize + 1) == source
      end
      current = File.lstat(path)
      return result("REFUSED", "shortcut changed; left untouched") unless current.ino == original.ino && current.dev == original.dev

      File.unlink(path)
      result("PASS", "removed MASTER shortcut")
    end

    def validate_directory(path)
      stat = File.lstat(path)
      raise ArgumentError, "shortcut directory must be owned, real and not writable by other users" unless
        stat.directory? && stat.uid == Process.euid && (stat.mode & 0o022).zero?
    end

    def launcher(root)
      ruby = File.realpath(RbConfig.ruby)
      script = File.realpath(File.join(root, "MASTER", "bin", "master"))
      raise ArgumentError, "Ruby executable path is not suitable for a shebang" if ruby.match?(/\s/)
      raise ArgumentError, "MASTER executable missing" unless File.file?(script) && File.readable?(script)

      "#!#{ruby}\n# MASTER foreground launcher\nENV['MASTER_COMPACT'] ||= '1'\n" \
        "Dir.chdir(#{File.dirname(File.dirname(script)).dump})\nexec(#{ruby.dump}, #{script.dump})\n"
    end

    def result(status, reason) = Result.new(status: status, reason: reason, reply: "")
  end
end
