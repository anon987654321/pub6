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

    RAILS_ASSET_BUILD = %w[env RAILS_ENV=test RACK_ENV=test bin/rails dartsass:build].freeze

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
      apps = roots.include?("RAILS") ? rails_apps(files) : []
      ui_apps = apps.select { |directory, _, _| files.any? { |path| system_scope?(path, directory) } }
      entries += ui_apps.map { |directory, _, marker| [directory, RAILS_ASSET_BUILD, marker] }
      entries += apps
      if entries.empty?
        local = LOCAL.find { |directory, _, marker| present?(directory, marker) }
        entries = [local].compact
      end
      if entries.empty?
        @log.out("fix", "no applicable test command found")
        return false
      end

      # Evaluate every independent suite even when an earlier one fails.
      results = entries.uniq.map { |entry| verify(*entry) }
      ui_apps.each { |directory, _, _| results << verify_system(directory) }
      results.all?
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

    def system_scope?(path, directory)
      owned = path.start_with?("#{directory}/", "RAILS/__shared/", "RAILS/plugins/")
      owned && (Perception.rails_ui?(path) || path.include?("/test/system/"))
    end

    def verify_system(directory)
      unless ENV["MASTER_BROWSER_ISOLATED"] == "1"
        @log.out("fix", "verify #{directory}: system tests require network-isolated development host")
        return false
      end
      if Dir.glob("#{directory}/test/system/**/*_test.rb", base: @root).empty?
        @log.out("fix", "verify #{directory}: no system tests found")
        return false
      end

      argv = %w[env RAILS_ENV=test RACK_ENV=test bin/rails test:system]
      @log.out("fix", "verify #{directory}: #{argv.join(' ')} starting")
      ok = @tools.run_verification(argv, directory: directory, require_tests: true)
      @log.out("fix", "verify #{directory}: system tests #{ok ? 'PASS' : 'FAIL'}")
      ok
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
