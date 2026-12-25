# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "rbconfig"
require_relative "../../MASTER/contracts/studio"

class StudioContractTest < Minitest::Test
  def test_photograph_contract_reads_structured_result
    Dir.mktmpdir do |root|
      # The entrypoint lives at selfie/photograph.rb since 90b7ed8e moved the
      # photograph tools into selfie/; the fake STUDIO root mirrors that layout.
      FileUtils.mkdir_p(File.join(root, "photo", "selfie"))
      File.write(File.join(root, "photo", "selfie", "photograph.rb"), <<~RUBY)
        # frozen_string_literal: true
        require "json"
        abort "prompt interpreted as flags" unless ARGV.last == "test" && ARGV[-2] == "--"
        puts JSON.generate("still" => "/tmp/still.jpg")
      RUBY

      original = ENV["STUDIO_ROOT"]
      ENV["STUDIO_ROOT"] = root
      assert_equal({ "still" => "/tmp/still.jpg" }, Contracts::Studio.photograph(prompt: "test"))
    ensure
      ENV["STUDIO_ROOT"] = original
    end
  end

  def test_library_warnings_do_not_discard_a_finished_photograph
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "photo", "selfie"))
      File.write(File.join(root, "photo", "selfie", "photograph.rb"), <<~RUBY)
        require "json"
        warn "VIPS-WARNING **: unable to load vips-heif"
        $stdout.sync = true
        puts JSON.generate("ok" => true, "still" => "/tmp/still.jpg", "result" => { "shot" => 1 })
        warn "late warning"
      RUBY
      original = ENV["STUDIO_ROOT"]
      ENV["STUDIO_ROOT"] = root
      assert_equal "/tmp/still.jpg", Contracts::Studio.photograph(prompt: "test").fetch("still")
      assert_equal({ "shot" => 1 }, Contracts::Studio.photograph_plan(shot: {}))
    ensure
      ENV["STUDIO_ROOT"] = original
    end
  end

  def test_photograph_api_reports_a_crash_that_prints_no_json
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "photo", "selfie"))
      File.write(File.join(root, "photo", "selfie", "photograph.rb"), "abort 'renderer exploded'\n")
      original = ENV["STUDIO_ROOT"]
      ENV["STUDIO_ROOT"] = root
      error = assert_raises(RuntimeError) { Contracts::Studio.photograph_plan(shot: {}) }
      assert_includes error.message, "STUDIO photograph failed: renderer exploded"
    ensure
      ENV["STUDIO_ROOT"] = original
    end
  end

  def test_bounded_runner_stops_a_hung_child_and_keeps_its_partial_output
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    output, status = Contracts::Studio.run_bounded(
      [RbConfig.ruby, "-e", "STDOUT.sync = true; print 'started'; sleep 30"],
      chdir: Dir.tmpdir,
      timeout: 1.0
    )
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

    assert_includes output, "started"
    assert_equal 124, status
    assert_operator elapsed, :<, 3
  end

  def test_canonical_media_entrypoints_are_addressable
    assert Contracts::Studio.photograph_script
    assert Contracts::Studio.dilla_script
    assert Contracts::Studio.postpro_script
    assert Contracts::Studio.replicate_script
  end

  def test_output_path_contract_delegates_to_studio_and_uses_utc_dates
    original = %w[STUDIO_ROOT XDG_DATA_HOME DILLA_OUTPUT_DIR]
      .to_h { |name| [name, ENV[name]] }

    Dir.mktmpdir do |dir|
      ENV.delete("STUDIO_ROOT")
      ENV["XDG_DATA_HOME"] = File.join(dir, "xdg-data")
      ENV.delete("DILLA_OUTPUT_DIR")

      at = Time.iso8601("2026-01-02T00:30:00+02:00")
      expected = File.join(File.realpath(dir), "xdg-data", "dilla-renders", "2026-01-01")
      assert_equal expected,
                   Contracts::Studio.output_path(kind: :dilla_render_directory, at:)
    end
  ensure
    original&.each do |name, value|
      value.nil? ? ENV.delete(name) : ENV[name] = value
    end
  end

  def test_unknown_output_path_kind_is_rejected_before_dispatch
    error = assert_raises(ArgumentError) do
      Contracts::Studio.output_path(kind: :unknown)
    end

    assert_match(/unknown STUDIO output path kind/, error.message)
  end
end
