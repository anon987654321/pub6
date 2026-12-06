# frozen_string_literal: true

module Master
  # Run the existing product-owned checks; do not substitute MASTER's tests
  # for a product suite. Commands are fixed here, never model-proposed.
  class Verification
    PRODUCT = {
      "MASTER" => [["MASTER", %w[rake test], "Rakefile"]],
      "RAILS" => [[".", %w[ruby RAILS/test/run_all.rb], "RAILS/test/run_all.rb"]],
      "OPENBSD" => [[".", %w[ruby OPENBSD/test/run_all.rb], "OPENBSD/test/run_all.rb"]],
      "STUDIO" => [["STUDIO/replicate", %w[rake check test], "Rakefile"]],
      "BIZ" => [[".", %w[ruby BIZ/tools/bp_verify.rb], "BIZ/tools/bp_verify.rb"]]
    }.freeze
    LOCAL = [[".", %w[rake test], "Rakefile"], [".", %w[bin/rails test], "bin/rails"],
             [".", %w[bundle exec rspec], ".rspec"]].freeze

    def initialize(root:, tools:, log: Log)
      @root = root
      @tools = tools
      @log = log
    end

    def run(files)
      roots = files.map { |path| path.split("/").first }.uniq
      entries = roots.filter_map { |root| PRODUCT[root] }.flatten(1)
      if roots.include?("RAILS") || files.any? { |path| path == "MASTER/data/tokens.yml" || path.start_with?("MASTER/tools/design_") }
        entries += [[".", %w[ruby MASTER/tools/design_tokens.rb --check], "MASTER/tools/design_tokens.rb"]]
      end
      entries += rails_apps(files) if roots.include?("RAILS")
      if entries.empty?
        local = LOCAL.find { |directory, _, marker| present?(directory, marker) }
        entries = [local].compact
      end
      if entries.empty?
        @log.out("fix", "no applicable test command found")
        return false
      end

      # Evaluate every independent suite even when an earlier one fails.
      entries.uniq.map { |entry| verify(*entry) }.all?
    end

    private

    def rails_apps(files)
      apps = Dir.glob("RAILS/*/bin/rails", base: @root).sort
      shared = files.any? { |path| path.start_with?("RAILS/__shared/", "RAILS/plugins/") || path.count("/") == 1 }
      apps.filter_map do |path|
        directory = File.dirname(File.dirname(path))
        next unless shared || files.any? { |file| file.start_with?("#{directory}/") }

        [directory, %w[bin/rails test], "bin/rails"]
      end
    end

    def present?(directory, marker) = File.file?(File.join(@root, directory, marker))

    def verify(directory, argv, marker)
      unless present?(directory, marker)
        @log.out("fix", "verify #{directory}: missing #{marker}")
        return false
      end

      @log.out("fix", "verify #{directory}: #{argv.join(' ')} starting")
      ok = @tools.run_verification(argv, directory: directory)
      @log.out("fix", "verify #{directory}: #{ok ? 'PASS' : 'FAIL'}")
      ok
    end
  end
end
