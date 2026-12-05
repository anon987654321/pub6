# frozen_string_literal: true

require "json"
require "open3"
require "rbconfig"
require "time"

module Contracts
  module Studio
    PHOTOGRAPH_TIMEOUT = Integer(ENV.fetch("STUDIO_PHOTOGRAPH_TIMEOUT", "120"))
    OUTPUT_PATH_TIMEOUT = Integer(ENV.fetch("STUDIO_OUTPUT_PATH_TIMEOUT", "10"))
    OUTPUT_PATH_COMMANDS = {
      reference_root: "reference-root",
      dilla_render_directory: "dilla-render-directory",
    }.freeze
    # Answers that do not depend on the clock, per STUDIO root and environment:
    # each query boots dilla.rb, and one dispatch asks for reference_root
    # several times (seconds per call on the 8 GB Mac).
    OUTPUT_PATH_LOCK = Mutex.new

    module_function

    def root
      value = ENV["PUB5_STUDIO_ROOT"].to_s.strip
      return File.expand_path(value) unless value.empty?

      File.expand_path("../../../../../STUDIO", __dir__)
    end

    def dilla_script = first_file("dilla/dilla.rb")
    def photograph_script = first_file("lora/photograph.rb")
    def postpro_script = first_file("postpro/postpro.rb")
    def replicate_script = first_file("replicate/client.rb")

    def first_file(relative)
      path = File.join(root, relative)
      File.file?(path) ? path : nil
    end

    # Query STUDIO's own path authority over the executable boundary. RAILS
    # must not load STUDIO/replicate/output_paths.rb as a sibling implementation.
    def output_path(kind:, at: Time.now.utc)
      return query_output_path(kind:, at:) if kind.to_sym == :dilla_render_directory

      key = [kind.to_sym, root, ENV.to_h]
      OUTPUT_PATH_LOCK.synchronize { output_path_cache[key] ||= query_output_path(kind:, at:) }
    end

    def output_path_cache = (@output_path_cache ||= {})

    def query_output_path(kind:, at:)
      command = OUTPUT_PATH_COMMANDS.fetch(kind.to_sym) do
        raise ArgumentError, "unknown STUDIO output path kind: #{kind.inspect}"
      end
      script = dilla_script or raise "STUDIO Dilla entrypoint is unavailable"

      argv = [RbConfig.ruby, script, "output-path", command]
      argv << at.utc.iso8601 if kind.to_sym == :dilla_render_directory
      output, status = run_bounded(argv, chdir: root, timeout: OUTPUT_PATH_TIMEOUT)
      unless status.success?
        detail = output.lines.last(5).join.strip
        raise "STUDIO output-path failed: #{detail.empty? ? "exit #{status.exitstatus}" : detail}"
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
      argv.concat(["--duration", duration.to_i.to_s, prompt.to_s])
      output, status = run_bounded(argv, chdir: root)
      raise "STUDIO photograph failed: #{output.lines.last.to_s.strip}" unless status.success?

      JSON.parse(output)
    end

    # RAILS sends a structured capture plan to the same STUDIO boundary used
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
      response = JSON.parse(output.lines.map(&:strip).reject(&:empty?).last.to_s)
      raise "STUDIO photograph failed: #{response['error'] || status.exitstatus}" unless status.success? && response["ok"]

      response.fetch("result")
    end

    # Output and status of argv. A child still running at the timeout is killed
    # with its process group; its partial output is kept and its status fails.
    def run_bounded(argv, chdir:, timeout: PHOTOGRAPH_TIMEOUT)
      Open3.popen2e(*argv, chdir:, pgroup: true) do |stdin, out, wait|
        stdin.close
        reader = Thread.new { out.read }
        timed_out = !wait.join(timeout)
        Process.kill("KILL", -wait.pid) if timed_out
        status = wait.value
        output = reader.join(2) ? reader.value.to_s : ""
        output += "\nSTUDIO command timed out after #{timeout}s" if timed_out
        [output, status]
      end
    end
  end
end
