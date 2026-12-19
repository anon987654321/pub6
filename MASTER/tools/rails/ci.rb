# frozen_string_literal: true

require "rbconfig"
require "yaml"
require_relative "../../lib/master/log"
require_relative "../../lib/master/process_runner"
require_relative "../../lib/master/production_host"

module Master
  # Workstation CI: one runner, complete output, no cached acceptance.
  class RailsCI
    ROOT = File.expand_path("../../../RAILS", __dir__)
    TIMEOUT = 3600

    def self.refuse_production!
      abort "ci0: production host: CI prohibited" if ProductionHost.detected? || File.exist?("/etc/relayd.conf")
    end

    # Freeze before config/boot loads Bundler. Acceptance never resolves a new bundle.
    def self.freeze_bundle!(directory)
      refuse_production!
      Dir.chdir(directory)
      abort "ci0: #{File.basename(directory)}: missing Gemfile.lock; resolve the candidate bundle off-host" unless File.file?("Gemfile.lock")

      ENV["BUNDLE_GEMFILE"] = File.expand_path("Gemfile")
      ENV["BUNDLE_FROZEN"] = "true"
    end

    def self.run(app, &steps)
      refuse_production!
      ENV["CI"] = "true"
      runner = new(app)
      runner.instance_eval(&steps)
      exit 1 unless runner.success?
      runner
    end

    def initialize(app, io: $stdout, cwd: Dir.pwd, timeout: TIMEOUT)
      self.class.refuse_production!
      @app = app
      @io = io
      @cwd = cwd
      @timeout = timeout
      @results = []
    end

    def step(name, *argv)
      Log.out("ci", "#{@app}: running #{name}", io: @io)
      output, status = ProcessRunner.capture(argv, cwd: @cwd, timeout: @timeout)
      @io.puts(output) unless output.empty?
      @results << status
      Log.out("ci", "#{@app}: #{name}: #{status.zero? ? 'PASS' : "FAIL (#{status})"}", io: @io)
      status.zero?
    rescue SystemCallError => error
      @results << 1
      Log.out("ci", "#{@app}: #{name}: FAIL (#{error.message})", io: @io)
      false
    end

    def app_suite(app, directory)
      Log.out("ci", "fleet: running #{app}", io: @io)
      ok = system(RbConfig.ruby, File.join(directory, "bin", "ci"), chdir: directory)
      @results << (ok ? 0 : 1)
    end

    def success?
      passed = @results.count(&:zero?)
      Log.out("ci", "#{@app}: #{passed} of #{@results.size} steps passed", io: @io)
      !@results.empty? && @results.all?(&:zero?)
    end

    def self.fleet
      refuse_production!
      apps = YAML.safe_load_file(File.join(ROOT, "apps.yml")).fetch("apps")
      runner = new("fleet", cwd: ROOT)
      runner.step("contracts", RbConfig.ruby, File.join(ROOT, "test", "run_all.rb"))
      apps.select { |_, spec| spec.fetch("deploy_root").start_with?("RAILS/") }
          .sort_by { |_, spec| spec.fetch("deploy_order") }.each do |app, spec|
        abort "ci0: invalid app path: #{app}" unless spec.fetch("deploy_root") == "RAILS/#{app}" &&
          app.match?(/\A[a-z][a-z0-9_]*\z/)
        directory = File.join(ROOT, app)
        # Each app owns its own bounded process groups; do not nest group deadlines.
        runner.app_suite(app, directory)
      end
      runner.success? ? 0 : 1
    end
  end
end

exit Master::RailsCI.fleet if $PROGRAM_NAME == __FILE__
