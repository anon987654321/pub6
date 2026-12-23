# frozen_string_literal: true

require_relative "helper"

# Sections 1314/1315/1343 of the acceptance checklist, wired into executable
# enforcement: machine-readable surfaces carry no ANSI escapes and no
# decorative noise — box-drawing borders, banners, dingbats or emoji.
class TestMachineOutputNoise < Minitest::Test
  NOISE = %r{\e\[|\e\]|[\u{2500}-\u{257F}\u{2600}-\u{27BF}\u{1F300}-\u{1FAFF}]}.freeze

  def setup
    @dir = Dir.mktmpdir
    @io = StringIO.new
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def assert_quiet(output, label)
    match = output.match(NOISE)
    refute match, "#{label} emitted decorative noise: #{match[0].inspect}" if match
  end

  def dispatch(root: File.expand_path("../..", __dir__), state_dir: @dir, argv:, env: {})
    cli = Master::CLI.new(io: @io, provider: nil, voice: nil, root: root,
                          state_dir: state_dir, env: env)
    _out, _err = capture_io { cli.dispatch(argv) }
    @io.string
  end

  def test_dmesg_plain_and_json_surfaces_stay_quiet
    ledger = Master::Ledger.new(dir: @dir)
    ledger.record(tool: "read", target: "MASTER/README.md", ok: true)
    ledger.record(tool: "run", target: "MASTER/test", ok: false, exit: 1, verification: "test_suite")

    @io.truncate(0); @io.rewind
    assert_quiet dispatch(argv: %w[dmesg]), "dmesg plain"
    @io.truncate(0); @io.rewind
    assert_quiet dispatch(argv: %w[dmesg --json]), "dmesg --json"
  end

  def test_todo_json_stays_quiet
    @io.truncate(0); @io.rewind
    document = JSON.parse(dispatch(argv: %w[todo --json]))
    assert_equal 1, document.fetch("schema")
    rows = document.fetch("rows")
    assert rows.is_a?(Array) && rows.any?, "todo --json emitted rows"
    assert_quiet @io.string, "todo --json"
  end

  def test_refinements_json_stays_quiet
    @io.truncate(0); @io.rewind
    document = JSON.parse(dispatch(argv: %w[refinements --json MASTER]))
    assert_equal 1, document.fetch("schema")
    leads = document.fetch("candidates")
    assert leads.is_a?(Array), "refinements --json emitted leads"
    assert_quiet @io.string, "refinements --json"
  end

  def test_sandbox_json_stays_quiet
    @io.truncate(0); @io.rewind
    document = JSON.parse(dispatch(argv: %w[sandbox --json], env: {}))
    assert_equal 1, document.fetch("schema")
    assert document.key?("status"), "sandbox --json keeps its inventory beside the schema"
    @io.truncate(0); @io.rewind
    assert_quiet dispatch(argv: %w[sandbox --json], env: {}), "sandbox --json"
  end

  def test_affected_json_stays_quiet
    @io.truncate(0); @io.rewind
    plan = JSON.parse(dispatch(argv: %w[affected --json]))
    assert_equal 1, plan.fetch("schema")
    assert_equal false, plan.fetch("proof")
    assert_quiet @io.string, "affected --json"
  end
end
