# frozen_string_literal: true

module Master
  # Speech for the CLI. On by default in an interactive terminal. Speaks prose
  # only and never blocks: a new utterance stops the previous one.
  # MASTER_TTS=0 silences it; MASTER_TTS=1 forces it on; MASTER_TTS_ENGINE picks one.
  class Voice
    # Engine order is preference order; each entry is the command prefix the
    # spoken words are appended to.
    ENGINES = {
      "termux-tts-speak" => ["termux-tts-speak"],
      "say" => ["say"],
      "espeak-ng" => ["espeak-ng", "-v", "nb"],
      "espeak" => ["espeak"],
      "spd-say" => ["spd-say", "--wait"]
    }.freeze
    MAX_CHARS = 1_500

    attr_reader :engine

    # A Voice, or nil when silenced, not interactive, or no engine exists.
    def self.from_env(env = ENV, tty: $stdout.tty?, log: Log)
      return nil if env["MASTER_TTS"] == "0" || (!tty && env["MASTER_TTS"] != "1")

      name = env["MASTER_TTS_ENGINE"] || ENGINES.keys.find { |engine| on_path?(engine, env) }
      return new(name) if name && ENGINES.key?(name)

      log.out("voice", "off: no speech engine found (#{ENGINES.keys.join(', ')})")
      nil
    end

    def self.on_path?(command, env)
      env.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, command)) }
    end

    def initialize(engine, spawner: ->(argv) { Process.spawn(*argv, %i[out err] => File::NULL) })
      @engine = engine
      @spawner = spawner
      @pid = nil
    end

    def speak(text)
      words = spoken(text)
      return if words.empty?

      stop
      @pid = @spawner.call(ENGINES.fetch(@engine) + [words])
      Process.detach(@pid) if @pid.is_a?(Integer)
    end

    def stop
      return unless @pid.is_a?(Integer)

      begin
        Process.kill("TERM", @pid)
      rescue Errno::ESRCH
        # already finished speaking
      ensure
        @pid = nil
      end
    end

    # Prose a listener can follow: no code, links, markup, or status line.
    def spoken(text)
      prose = text.to_s
                 .gsub(/```.*?```/m, " ")
                 .gsub(/`[^`]*`/, " ")
                 .gsub(/^\s*status:.*$/i, " ")
                 .gsub(%r{https?://\S+}, " ")
                 .delete("*_")
                 .gsub(/[#>|\[\]]/, " ")
                 .gsub(/\s+/, " ")
                 .gsub(/\s+([,.;:!?])/, "\\1")
                 .strip
      return prose if prose.size <= MAX_CHARS

      "#{prose[0, MAX_CHARS].sub(/\s\S*\z/, "")}."
    end
  end
end
