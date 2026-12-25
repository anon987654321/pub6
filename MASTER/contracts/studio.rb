# frozen_string_literal: true

require "json"
require_relative "../lib/master/execution"
require "rbconfig"
require "time"

module Contracts
  module Studio
    # Fail-safe timeout parsing: an unset, blank or non-integer value returns
    # the default; a non-positive value is clamped to it too. Never raises at
    # load time.
    def self.bounded_env_timeout(name, default)
      value = ENV.fetch(name, default.to_s).to_s.strip
      return default if value.empty?

      parsed = Integer(value, exception: false)
      return default unless parsed && parsed.positive?

      parsed
    rescue ArgumentError
      default
    end
    private_class_method :bounded_env_timeout

    PHOTOGRAPH_TIMEOUT = bounded_env_timeout("STUDIO_PHOTOGRAPH_TIMEOUT", 120)
    OUTPUT_PATH_TIMEOUT = bounded_env_timeout("STUDIO_OUTPUT_PATH_TIMEOUT", 10)
    OUTPUT_PATH_COMMANDS = {
      reference_root: "reference-root",
      dilla_render_directory: "dilla-render-directory",
    }.freeze

    module_function

    def root
      value = ENV["STUDIO_ROOT"].to_s.strip
      return File.expand_path(value) unless value.empty?

      File.expand_path("../../STUDIO", __dir__)
    end

    def studio_cli = first_file("repligen/bin/studio")
    def photograph_script = first_file("photo/selfie/photograph.rb")
    def postpro_script = first_file("photo/postpro/postpro.rb")
    def replicate_script = first_file("repligen/client.rb")

    def first_file(relative)
      path = File.join(root, relative)
      File.file?(path) ? path : nil
    end

    # Query STUDIO's own path authority over the executable boundary. MASTER
    # must not load STUDIO/repligen/output_paths.rb as a sibling implementation.
    def output_path(kind:, at: Time.now.utc)
      command = OUTPUT_PATH_COMMANDS.fetch(kind.to_sym) do
        raise ArgumentError, "unknown STUDIO output path kind: #{kind.inspect}"
      end
      script = studio_cli or raise "STUDIO command line is unavailable"

      argv = [RbConfig.ruby, script, "output-path", command]
      argv << at.utc.iso8601 if kind.to_sym == :dilla_render_directory
      output, status = run_bounded(argv, chdir: root, timeout: OUTPUT_PATH_TIMEOUT)
      unless status.zero?
        detail = output.lines.last(5).join.strip
        raise "STUDIO output-path failed: #{detail.empty? ? "exit #{status}" : detail}"
      end

      paths = output.lines.map(&:strip).reject(&:empty?)
      raise "STUDIO output-path returned #{paths.length} paths; expected exactly one" unless paths.one?

      path = paths.fetch(0)
      raise "STUDIO output-path returned a relative path" unless path.start_with?(File::SEPARATOR)

      path
    end

    def photograph(prompt:, film: false, duration: 5)
      script = photograph_script or raise "STUDIO photograph entrypoint is unavailable"
      argv = [RbConfig.ruby, script]
      argv << "--film" if film
      argv.concat(["--duration", duration.to_i.to_s, "--", prompt.to_s])
      output, status = run_bounded(argv, chdir: root)
      raise "STUDIO photograph failed: #{output.lines.last.to_s.strip}" unless status.zero?

      structured_result(output) or raise "STUDIO photograph failed: no structured result"
    end

    # MASTER sends a structured capture plan to the same STUDIO boundary used
    # for rendering. Planning is local and never starts a provider prediction.
    def photograph_plan(shot:)
      photograph_api({ "action" => "plan", "shot" => shot })
    end

    def photograph_shot(shot:, subject:, grade_seed: nil)
      photograph_api({ "action" => "render_shot", "shot" => shot, "subject" => subject, "grade_seed" => grade_seed },
                     timeout: 7_200)
    end

    def photograph_candidates(shots:, subject:, max_predictions:)
      photograph_api({ "action" => "render_candidates", "shots" => shots, "subject" => subject,
                       "max_predictions" => max_predictions }, timeout: 7_500)
    end

    def photograph_api(request, timeout: PHOTOGRAPH_TIMEOUT)
      script = photograph_script or raise "STUDIO photograph entrypoint is unavailable"
      output, status = run_bounded([RbConfig.ruby, script, "api", JSON.generate(request)], chdir: root, timeout:)
      response = structured_result(output)
      unless status.zero? && response && response["ok"]
        detail = (response && response["error"]) || output.lines.map(&:strip).reject(&:empty?).last
        raise "STUDIO photograph failed: #{detail.to_s.empty? ? "exit #{status}" : detail}"
      end

      response.fetch("result")
    end

    # STUDIO prints one JSON object on its own line. Native libraries may warn
    # on the same stream before or after it, and a warning is not a failure.
    def structured_result(output)
      output.lines.reverse_each do |line|
        value = JSON.parse(line)
        return value if value.is_a?(Hash)
      rescue JSON::ParserError
        next
      end
      nil
    end

    def run_bounded(argv, chdir:, timeout: PHOTOGRAPH_TIMEOUT)
      Master::ProcessRunner.capture(argv, cwd: chdir, timeout:)
    end
  end
end
