# frozen_string_literal: true

# A host without a locale would read UTF-8 source and ledgers as US-ASCII.
Encoding.default_external = Encoding::UTF_8

module Master
  ROOT = File.expand_path("..", __dir__)
  EXIT_CODES = { "PASS" => 0, "FAIL" => 1, "INCONCLUSIVE" => 2, "REFUSED" => 3 }.freeze
  Result = Struct.new(:status, :reason, :reply, :cause, keyword_init: true)
end

# libvips links the system libxml2. Nokogiri binds whichever build it meets
# first, and an old libxml2 rejects the namespace wildcards that Nokogiri's CSS
# translation emits, so every selector fails. Binding Nokogiri's own build at
# load time keeps CSS working wherever libvips arrives later.
begin
  require "nokogiri"
rescue LoadError
  nil
end

require_relative "master/parser_binding"
Master::ParserBinding.verify!

require_relative "master/log"
require_relative "master/constitution"
require_relative "master/concurrency"
require_relative "master/receipts"
require_relative "master/structured_output"
require_relative "master/verdict"
require_relative "master/tools"
require_relative "master/capabilities"
require_relative "master/provider"
require_relative "master/agent"
require_relative "master/computer_use"
require_relative "master/law"
require_relative "master/scan"
require_relative "master/fix"
require_relative "master/voice"
require_relative "master/cli"
