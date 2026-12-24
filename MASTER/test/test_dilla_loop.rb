# frozen_string_literal: true

require "stringio"
require_relative "helper"
require_relative "../lib/master/dilla_loop"

# Dilla renders one beat and keeps a local player in the foreground. It runs
# off-host only, and it never reports a take it did not render.
class TestDillaLoop < Minitest::Test
  class Ledger
    attr_reader :records

    def initialize = @records = []

    def record(**fields) = @records << fields
  end

  class Runner
    def initialize(code:, output: "")
      @code, @output = code, output
    end

    def capture(*)
      [@output, @code]
    end
  end

  def setup
    @tmp = Dir.mktmpdir("master-dilla-")
  end

  def teardown = FileUtils.rm_r(@tmp)

  def loop_with(env: {}, code: 0, output: "")
    @ledger = Ledger.new
    Master::DillaLoop.new(env: env, io: StringIO.new, ledger: @ledger,
                          runner: Runner.new(code: code, output: output))
  end

  def test_the_service_host_refuses_before_any_render
    result = loop_with(env: { "MASTER_PRODUCTION" => "1" }).run

    assert_equal "REFUSED", result.status
    assert_includes result.reason, "off-host only"
    assert_empty @ledger.records
  end

  def test_a_missing_local_player_is_reported_before_a_render
    result = loop_with(env: { "PATH" => "" }).run

    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "install a local player"
    assert_empty @ledger.records
  end

  def test_a_failed_render_records_the_stage_and_reports_no_take
    result = loop_with(env: build_env, code: 1, output: "engine error").run

    assert_equal "INCONCLUSIVE", result.status
    assert_includes result.reason, "beat render failed"
    render = @ledger.records.first
    assert_equal "render", render.fetch(:target)
    refute render.fetch(:ok)
    assert_includes render.fetch(:output), "engine error"
  end

  private

  # A PATH holding a fake local player, so the loop reaches the render stage.
  def build_env
    dir = File.join(@tmp, "bin")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "ffplay"), "")
    File.chmod(0o755, File.join(dir, "ffplay"))
    { "PATH" => dir }
  end
end
