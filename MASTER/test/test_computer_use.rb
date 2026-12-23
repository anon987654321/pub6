# frozen_string_literal: true

require_relative "helper"
require_relative "../lib/master/computer_use"

# A detached node error; the adapter matches the class name substring, so a
# local double with this shape exercises the same translation as ferrum's.
class NodeNotFoundError < StandardError; end

# A scripted CDP endpoint: canned trees, quads per backend node, recorded
# commands, screenshots and navigations.
class FakePage
  attr_reader :commands, :screenshots, :evaluations
  attr_accessor :current_url, :tree, :dead, :redirect

  def initialize(tree: [])
    @tree = tree
    @quads = {}
    @commands = []
    @screenshots = []
    @evaluations = []
    @navigations = []
    @current_url = ""
  end

  def place(id, x, y, stale_first: false)
    @quads[id] = {calls: 0, x: x, y: y, stale_first: stale_first}
    self
  end

  def go_to(url)
    raise @dead if @dead

    @navigations << url
    @current_url = @redirect || url
  end

  def close = (@closed = true)

  def closed? = @closed == true

  def navigations = @navigations

  def screenshot(path:, full: false)
    raise @dead if @dead

    @screenshots << path
    File.binwrite(path, "PNGDATA")
  end

  def command(method, **params)
    raise @dead if @dead

    @commands << [method, params]
    case method
    when "Accessibility.getFullAXTree" then {"nodes" => @tree}
    when "DOM.getContentQuads"
      placed = @quads[params[:backendNodeId]]
      return {"quads" => []} unless placed

      placed[:calls] += 1
      raise NodeNotFoundError, "backend node detached" if placed[:stale_first] && placed[:calls] == 1

      {"quads" => [[placed[:x] - 10, placed[:y] - 5, placed[:x] + 10, placed[:y] - 5,
                    placed[:x] + 10, placed[:y] + 5, placed[:x] - 10, placed[:y] + 5]]}
    else
      {}
    end
  end
end

class FakeBrowser
  attr_reader :options, :pages

  def initialize(**options)
    @options = options
    @pages = []
  end

  def create_page
    @pages << FakePage.new
    @pages.last
  end

  def quit = (@quit = true)

  def quit? = @quit == true
end

module TreeHelpers
  AX = ->(role, name, id, value: nil, ignored: false) {
    {"nodeId" => id.to_s, "backendDOMNodeId" => id, "role" => {"value" => role}, "name" => {"value" => name},
     "value" => {"value" => value}, "ignored" => ignored}.compact
  }
end

class TestComputerUseTree < Minitest::Test
  include TreeHelpers

  def test_sensitive_field_values_leave_the_tree_redacted
    tree = [
      AX.("textField", "E-mail", 11, value: "me@example.no"),
      AX.("passwordField", "hidden-password", 12, value: "hunter2"),
      AX.("button", "Sign in", 13)
    ]
    redacted = Master::ComputerUse.redact_tree(Master::ComputerUse.normalize_tree("nodes" => tree))
    assert_equal Master::ComputerUse::REDACTED, redacted[0][:value]
    assert redacted[0][:redacted]
    assert_equal "E-mail", redacted[0][:name]
    assert_equal Master::ComputerUse::REDACTED, redacted[1][:name]
    assert_equal Master::ComputerUse::REDACTED, redacted[1][:value]
    assert_nil redacted[2][:redacted]
  end

  def test_tree_diff_reports_added_removed_and_changed_nodes
    before = Master::ComputerUse.normalize_tree("nodes" => [AX.("button", "Buy", 1), AX.("link", "Docs", 2), AX.("heading", "Cart", 3, value: "Cart")])
    after = Master::ComputerUse.normalize_tree("nodes" => [AX.("button", "Buy", 1), AX.("heading", "Basket", 3), AX.("button", "Pay", 4)])
    diff = Master::ComputerUse.tree_diff(before, after)
    assert_equal [4], diff[:added].map { |node| node[:backend_node_id] }
    assert_equal [2], diff[:removed].map { |node| node[:backend_node_id] }
    assert_equal [3], diff[:changed].map { |node| node[:backend_node_id] }
    assert_equal [:name, :value], diff[:changed].first[:changed_fields]
  end
end

class TestComputerUseSession < Minitest::Test
  include TreeHelpers

  def setup
    @ledger = Master::Ledger.new
    @root = File.realpath(Dir.mktmpdir)
    @factory = ->(_options) { @browser = FakeBrowser.new }
  end

  def teardown
    Master::ComputerUse::Session.close_all
    FileUtils.rm_rf(@root)
  end

  # The session owns its page; the test reaches the same object through the
  # browser it fabricated and scripts it before acting.
  def page = @browser.pages.first

  def session(**given)
    options = {origins: ["http://brgen.test/"], ledger: @ledger, browser_factory: @factory, root: @root}
    s = Master::ComputerUse::Session.open(given.delete(:name) || :work, **options.merge(given))
    page.tree = [
      AX.("button", "Sign in", 10),
      AX.("textField", "E-mail", 11, value: "me@example.no"),
      AX.("link", "Prices", 12)
    ]
    page.place(10, 200, 100)
    page.place(11, 200, 140, stale_first: true)
    page.place(12, 200, 180)
    s
  end

  def test_launch_is_local_only_isolated_and_production_refuses
    options = nil
    factory = ->(given) { options = given; raise NotImplementedError, "not launched here" }
    assert_raises(NotImplementedError) { session(browser_factory: factory) }
    assert_equal "MAP * 127.0.0.1", options.fetch("host-resolver-rules")
    assert_equal @root, options.fetch("user-data-dir")
    assert_equal "basic", options.fetch("password-store")

    assert_raises(Master::ComputerUse::Error) do
      session(name: :prod, env: {"MASTER_PRODUCTION" => "1"})
    end
    refute Master::ComputerUse::Session.active?(:prod)
  end

  def test_sessions_isolate_user_data_dirs_and_names
    one = session(name: :one)
    two = session(name: :two, root: nil)
    refute_equal one.user_data_dir, two.user_data_dir
    assert File.directory?(two.user_data_dir)
    assert_raises(ArgumentError) { session(name: :two) }

    one.close
    refute Master::ComputerUse::Session.active?(:one)
    assert File.directory?(one.user_data_dir), "a foreign root is never deleted"

    three = session(name: :three, root: nil)
    owned = three.user_data_dir
    three.close
    refute File.directory?(owned), "an owned root is cleaned up"
  end

  def test_scope_gate_refuses_unknown_out_of_scope_and_closed_sessions
    s = session(actions: %w[navigate read_tree])
    receipt = s.dispatch(:click, target: {role: "button", name: "Sign in"})
    assert_equal false, receipt.ok
    assert_equal "REFUSED", receipt.status
    assert_includes receipt.output, "action outside session scope"
    refute_includes page.commands.map(&:first), "Input.dispatchMouseEvent"

    receipt = s.dispatch(:delete)
    assert_equal "REFUSED", receipt.status
    assert_includes receipt.output, "unknown action"

    s.close
    receipt = s.dispatch(:read_tree)
    assert_equal "REFUSED", receipt.status
    assert_includes receipt.output, "session is closed"
  end

  def test_navigate_allows_scoped_origins_and_records_the_final_url
    s = session
    receipt = s.dispatch(:navigate, url: "http://brgen.test/market")
    assert receipt.ok
    assert_equal "http://brgen.test/market", receipt.after
    assert_equal ["http://brgen.test/market"], page.navigations

    receipt = s.dispatch(:navigate, url: "http://foreign.test/")
    assert_equal "REFUSED", receipt.status
    assert_includes receipt.output, "origin outside session scope"
    assert_equal 1, page.navigations.size

    page.redirect = "http://attacker.test/"
    receipt = s.dispatch(:navigate, url: "http://brgen.test/second")
    assert_equal "INCONCLUSIVE", receipt.status
    assert_includes receipt.output, "left the allowed origins"
    assert page.closed?, "an escaped page is closed at once"
  end

  def test_click_places_the_target_and_can_verify_a_postcondition
    s = session
    receipt = s.dispatch(:click, target: {role: "button", name: "Sign in"})
    assert receipt.ok
    pressed = page.commands.select { |method, _| method == "Input.dispatchMouseEvent" }
    assert_equal [["mousePressed", 200, 100], ["mouseReleased", 200, 100]],
                 pressed.map { |_, params| [params[:type], params[:x], params[:y]] }
    assert_equal "button Sign in", receipt.subject

    page.current_url = "http://brgen.test/market"
    receipt = s.dispatch(:click, target: {role: "link", name: "Prices"}, expect: {url: "/market"})
    assert receipt.ok
    assert_equal "postcondition", receipt.verification
    assert_includes receipt.output, "postcondition url /market"

    receipt = s.dispatch(:click, target: {role: "link", name: "Prices"},
                         expect: {exists: {role: "button", name: "Never"}})
    assert_equal false, receipt.ok
    assert_includes receipt.output, "postcondition exists button Never"
  end

  def test_type_targets_a_field_and_bounds_its_text
    s = session
    receipt = s.dispatch(:type, target: {role: "textField", name: "E-mail"}, text: "operator@brgen.no")
    assert receipt.ok
    insert = page.commands.assoc("Input.insertText")
    assert_equal "operator@brgen.no", insert[1][:text]
    pressed = page.commands.find { |method, params| method == "Input.dispatchMouseEvent" && params[:type] == "mousePressed" }
    assert_equal 140, pressed[1][:y], "typing lands where the field was placed"

    receipt = s.dispatch(:type, target: {role: "textField", name: "E-mail"}, text: "")
    assert_equal "INCONCLUSIVE", receipt.status
    receipt = s.dispatch(:type, target: {role: "textField", name: "E-mail"}, text: "x" * 5000)
    assert_equal "INCONCLUSIVE", receipt.status
  end

  def test_a_stale_element_is_re_resolved_once_then_reported_stale
    s = session
    receipt = s.dispatch(:click, target: {role: "textField", name: "E-mail"})
    assert receipt.ok
    assert_includes receipt.output, "after recovery from a stale element"
    quads = page.commands.count { |method, _| method == "DOM.getContentQuads" }
    assert_equal 2, quads, "one re-resolution, no more"

    page.tree = [AX.("button", "Vanishing", 99)]
    receipt = s.dispatch(:click, target: {role: "button", name: "Vanishing"})
    assert_equal false, receipt.ok
    assert_equal "INCONCLUSIVE", receipt.status
    assert_includes receipt.output, "stale element"
    assert s.open?, "a stale target is not a dead browser"
  end

  def test_scroll_is_bounded_and_carries_a_wheel_command
    s = session
    receipt = s.dispatch(:scroll, amount: 3)
    assert receipt.ok
    wheel = page.commands.assoc("Input.dispatchMouseEvent")
    assert_equal 360, wheel[1][:deltaY]
    receipt = s.dispatch(:scroll, amount: 99)
    assert receipt.ok
    wheel = page.commands.reverse.assoc("Input.dispatchMouseEvent")
    assert_equal 1200, wheel[1][:deltaY], "the wheel is clamped to ten ticks"
  end

  def test_screenshots_are_redacted_guarded_and_receipted
    s = session
    path = File.join(@root, "shots", "market.png")
    receipt = s.dispatch(:screenshot, path: path)
    assert receipt.ok
    assert_equal [path], page.screenshots
    assert_equal Digest::SHA256.hexdigest("PNGDATA"), receipt.before
    redaction = page.commands.select { |method, _| method == "Runtime.evaluate" }
    assert_equal 2, redaction.size, "redaction on before capture, off after"
    assert_includes redaction.first[1][:expression], Master::ComputerUse::REDACT_STYLE_ID
    assert_includes redaction.last[1][:expression], "remove()"

    receipt = s.dispatch(:screenshot, path: path)
    assert_equal "INCONCLUSIVE", receipt.status, "an existing screenshot is never overwritten"
    receipt = s.dispatch(:screenshot, path: "relative.png")
    assert_equal "INCONCLUSIVE", receipt.status
  end

  def test_read_tree_redacts_and_reports_a_digest
    s = session
    receipt = s.dispatch(:read_tree)
    assert receipt.ok
    assert_match(/\A3 nodes [0-9a-f]{64}\z/, receipt.output)

    page.tree = [AX.("button", "Sign in", 10), AX.("link", "Prices", 12)]
    receipt = s.dispatch(:read_tree)
    assert_match(/\A2 nodes /, receipt.output)
    redacted = Master::ComputerUse.redact_tree(Master::ComputerUse.normalize_tree("nodes" => page.tree))
    assert_equal 2, redacted.size
    assert_equal "Prices", redacted[1][:name]
  end

  def test_an_interrupted_session_recovers_on_the_next_dispatch
    # A ferrum-shaped death. When the real gem is loaded, reuse its error;
    # otherwise scope a double to this test so no other suite sees it.
    owned = !Object.const_defined?(:Ferrum, false)
    ferrum = owned ? Object.const_set(:Ferrum, Module.new) : Object.const_get(:Ferrum)
    added = !ferrum.const_defined?(:DeadBrowserError, false)
    ferrum.const_set(:DeadBrowserError, Class.new(StandardError)) if added
    begin
      s = session
      page.dead = Ferrum::DeadBrowserError.new("browser died")
      receipt = s.dispatch(:navigate, url: "http://brgen.test/")
      assert_equal "INCONCLUSIVE", receipt.status
      assert_includes receipt.output, "session interrupted: Ferrum::DeadBrowserError"
      assert s.interrupted?
      refute s.open?

      page.dead = nil
      receipt = s.dispatch(:read_tree)
      assert receipt.ok, "the next dispatch relaunches and succeeds"
      assert s.recovered?
      assert s.open?
    ensure
      ferrum.send(:remove_const, :DeadBrowserError) if added
      Object.send(:remove_const, :Ferrum) if owned
    end
  end

  def test_plain_failures_are_inconclusive_without_marking_the_session_dead
    s = session
    page.tree = []
    receipt = s.dispatch(:click, target: {role: "button", name: "Missing"})
    assert_equal "INCONCLUSIVE", receipt.status
    assert s.open?
  end
end

class TestMacosAccessibility < Minitest::Test
  Recording = Struct.new(:output, :status) do
    def capture(argv, cwd:, timeout:)
      calls << [argv, cwd, timeout]
      [output, status]
    end

    def calls = (@calls ||= [])
  end

  def test_unavailable_hosts_report_inconclusive_without_spawning_anything
    recorder = Recording.new("", 0)
    adapter = Master::ComputerUse::MacosAccessibility.new(runner: recorder, platform: "x86_64-linux")
    receipt = adapter.dispatch(:click, x: 10, y: 20)
    assert_equal "INCONCLUSIVE", receipt.status
    assert_empty recorder.calls, "no process is spawned on a foreign host"
  end

  def test_actions_translate_to_pinned_osascript_calls
    recorder = Recording.new("ok", 0)
    adapter = Master::ComputerUse::MacosAccessibility.new(runner: recorder, platform: "arm64-darwin23")
    adapter.stub(:available?, true) do
      assert adapter.dispatch(:click, x: 12, y: 34).ok
      assert adapter.dispatch(:type, text: 'he said "hi"').ok
      assert adapter.dispatch(:scroll, down: false).ok
    end
    scripts = recorder.calls.map { |argv, _, _| argv }
    assert_equal ["osascript", "-e", 'tell application "System Events" to click at {12, 34}'], scripts[0]
    assert_equal ["osascript", "-e", 'tell application "System Events" to keystroke "he said \\"hi\\""'], scripts[1]
    assert_equal ["osascript", "-e", 'tell application "System Events" to key code 116'], scripts[2]
    assert_equal Dir.tmpdir, recorder.calls[0][1]
    assert_equal Master::ComputerUse::MacosAccessibility::TIMEOUT, recorder.calls[0][2]
  end

  def test_a_failing_osascript_is_inconclusive_and_bad_arguments_named
    recorder = Recording.new("no access", 1)
    adapter = Master::ComputerUse::MacosAccessibility.new(runner: recorder, platform: "arm64-darwin23")
    adapter.stub(:available?, true) do
      receipt = adapter.dispatch(:type, text: "hello")
      assert_equal false, receipt.ok
      assert_equal "INCONCLUSIVE", receipt.status
      assert_equal 1, receipt.exit

      receipt = adapter.dispatch(:click, x: 1)
      assert_equal "INCONCLUSIVE", receipt.status
      assert_includes receipt.output, "action needs x and y"
      assert_empty recorder.calls.drop(1), "a malformed action never reaches osascript"
    end
  end
end
