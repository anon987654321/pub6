# frozen_string_literal: true

module Master
  # dmesg-style transcript: one factual line per event, "unit0: fact".
  module Log
    module_function

    def out(unit, fact, io: $stderr)
      io.puts("#{unit.to_s.downcase}0: #{fact}")
    end

    # A transcript line that carries its own label ("claims: none"), so the
    # caller's words are the whole line rather than a unit and a fact.
    def line(fact, io: $stderr)
      io.puts(fact)
    end

    def finding(finding, io: $stderr)
      out("law", finding.to_s, io: io)
    end
  end

  # UX055: a diagnostic that names a path prints it so a paste into a shell
  # or editor survives — forward slashes, `path:line` for a known location,
  # quoted only when the path itself needs quoting.
  module Copyable
    UNSAFE = %r{[^A-Za-z0-9_@%+=:,./-]}.freeze

    module_function

    def path(path, line: nil)
      shown = path.to_s.tr("\\", "/")
      shown = shown.gsub("'", "'\\\\''").then { |escaped| "'#{escaped}'" } if UNSAFE.match?(shown)
      line ? "#{shown}:#{line}" : shown
    end

    # Paths inside the checkout print root-relative, as every other command
    # names them; anything outside keeps the path it was given with.
    def relative(root, path)
      expanded = File.expand_path(path.to_s)
      # A symlinked root (macOS /var to /private/var) is the same checkout under either name.
      top = [File.expand_path(root.to_s), File.realpath(root.to_s)].uniq.find { |dir| expanded.start_with?("#{dir}/") }
      top ? expanded.delete_prefix("#{top}/") : path.to_s
    rescue SystemCallError
      path.to_s
    end
  end
end

module Master
  # Nokogiri translates CSS through whichever libxml2 the process loaded, and a
  # build older than the one it compiled against rejects that translation. The
  # symptom is every selector failing, one run in three, depending on which gem
  # bound libxml2 first. Probing the capability at load names the fault in one
  # line, and the suite holds it with a test that cannot pass while it is broken.
  module ParserBinding
    PROBE = "<p>probe</p>"

    module_function

    def broken?
      require "nokogiri"
      return false unless defined?(Nokogiri::HTML5)

      Nokogiri::HTML5.parse(PROBE).css("p").empty?
    rescue LoadError
      false
    rescue Nokogiri::XML::XPath::SyntaxError, Nokogiri::CSS::SyntaxError
      true
    end

    def reason
      loaded = Nokogiri::VERSION_INFO.dig("libxml", "loaded")
      compiled = Nokogiri::VERSION_INFO.dig("libxml", "compiled")
      "CSS selectors cannot be translated: libxml2 #{loaded} loaded, #{compiled} built; " \
        "provision the build Nokogiri expects"
    end

    # A broken binding is not fatal to commands that never read HTML, so the
    # load records it and carries on. The suite is where it must stop a merge.
    def verify!
      return false unless broken?

      warn("parser0: #{reason}")
      true
    end
  end
end
