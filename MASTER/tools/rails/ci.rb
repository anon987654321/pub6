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
      abort "ci0: production host: CI prohibited" if ProductionHost.detected? ||
        ENV["PUB5_CI_GUARD"] == "1" || File.exist?("/var/db/pub4_vps") ||
        File.exist?("/etc/relayd.conf")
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
    rescue SystemCallError => error
      @results << 1
      Log.out("ci", "#{@app}: #{name}: FAIL (#{error.message})", io: @io)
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
      apps.sort_by { |_, spec| spec.fetch("deploy_order", 0) }.each do |app, spec|
        next unless spec.fetch("deploy_root").start_with?("RAILS/")
        abort "ci0: invalid app path: #{app}" unless spec.fetch("deploy_root") == "RAILS/#{app}" &&
          app.match?(/\A[a-z][a-z0-9_]*\z/)
        directory = File.join(ROOT, app)
        runner.step(app, RbConfig.ruby, "-C", directory, File.join(ROOT, app, "bin", "ci"))
      end
      runner.success? ? 0 : 1
    end
  end
end

exit Master::RailsCI.fleet if $PROGRAM_NAME == __FILE__
