# frozen_string_literal: true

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
