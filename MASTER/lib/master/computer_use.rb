# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "rbconfig"
require "tmpdir"
require "uri"
require_relative "receipts"
require_relative "production_host"
require_relative "process_runner"
require_relative "sandbox"

module Master
  # The interaction frontier: named Chromium sessions over the DevTools
  # protocol plus an optional macOS Accessibility adapter, both bound to the
  # same scope, redaction, postcondition and recovery rules. A session is
  # disposable state, never credential state: one private user-data dir per
  # session, hosts pinned to loopback, origins and actions fixed at creation
  # and re-checked at every dispatch. Observation and action receipts share
  # the ordinary ledger.
  module ComputerUse
    ACTIONS = %w[navigate click type scroll screenshot read_tree].freeze
    SENSITIVE_ROLES = %w[passwordField textField textBox searchBox comboBox].freeze
    REDACTED = "[REDACTED]"
    REDACT_STYLE_ID = "__master_redact"
    MAX_NODES = 5000
    MAX_TYPE = 4096
    MAX_WHEEL = 10
    WHEEL_TICK = 120

    class Error < StandardError; end
    class StaleElement < Error; end

    module_function

    # Values of editable fields never leave the page unredacted: tree rows
    # for sensitive roles lose their value, password fields lose the name too.
    def redact_tree(nodes)
      nodes.map do |node|
        next node unless SENSITIVE_ROLES.include?(node[:role])

        node = node.merge(value: REDACTED, redacted: true)
        node[:role] == "passwordField" ? node.merge(name: REDACTED) : node
      end
    end

    # Public differences between two normalised trees, keyed by backend node
    # id; a node is changed when any observed attribute moved.
    def tree_diff(before, after)
      old = {}
      before.each { |node| old[node[:backend_node_id]] = node }
      seen = {}
      added, changed = [], []
      after.each do |node|
        id = node[:backend_node_id]
        seen[id] = true
        prior = old[id]
        if prior.nil?
          added << node
        elsif prior != node
          fields = (node.keys | prior.keys).select { |key| node[key] != prior[key] }
          changed << node.merge(changed_fields: fields.sort)
        end
      end
      removed = before.reject { |node| seen[node[:backend_node_id]] }
      {added: added, removed: removed, changed: changed}
    end

    def normalize_tree(reply)
      nodes = Array(reply && reply["nodes"])
      raise Error, "accessibility tree exceeds #{MAX_NODES} nodes" if nodes.size > MAX_NODES

      nodes.map do |node|
        {node_id: node["nodeId"], backend_node_id: node["backendDOMNodeId"],
         role: node.dig("role", "value"), name: node.dig("name", "value"),
         value: node.dig("value", "value"), ignored: node["ignored"] == true}
      end
    end

    def origin_of(url)
      uri = URI.parse(url.to_s)
      raise ArgumentError, "only http and https navigate" unless %w[http https].include?(uri.scheme)

      uri.origin
    end

    # One named, isolated Chromium session. The browser factory is a seam so
    # tests drive a double while production drives ferrum with the same
    # pinned local-only options the design probe already trusts.
    class Session
      BROWSER_OPTIONS = {
        "host-resolver-rules" => "MAP * 127.0.0.1",
        "no-first-run" => nil,
        "disable-background-networking" => nil,
        "disable-component-update" => nil,
        "disable-default-apps" => nil,
        "disable-sync" => nil,
        "password-store" => "basic"
      }.freeze
      NAME = /\A[a-z0-9_-]{1,32}\z/

      @registry = {}
      @mutex = Mutex.new

      class << self
        def open(name, origins:, actions: ACTIONS, ledger: Ledger.new, env: ENV, browser_factory: nil, root: nil)
          session = new(name, origins: origins, actions: actions, ledger: ledger, env: env,
                        browser_factory: browser_factory, root: root)
          @mutex.synchronize do
            raise ArgumentError, "session name already active: #{name}" if @registry.key?(name)

            session.launch
            @registry[name] = session
          end
          session
        end

        def active?(name) = @mutex.synchronize { @registry.key?(name) }

        def release(name) = @mutex.synchronize { @registry.delete(name) }

        def close_all
          @mutex.synchronize { @registry.keys.dup }.each do |name|
            @mutex.synchronize { @registry[name] }&.close
          end
        end
      end

      attr_reader :name, :origins, :actions, :user_data_dir

      def initialize(name, origins:, actions: ACTIONS, ledger: Ledger.new, env: ENV, browser_factory: nil, root: nil)
        raise ArgumentError, "session name must match #{NAME}" unless name.match?(NAME)
        raise ArgumentError, "a session needs at least one allowed origin" if Array(origins).empty?

        @name = name
        @origins = Array(origins).map { |url| ComputerUse.origin_of(url) }.uniq
        @actions = Array(actions).map(&:to_s)
        unknown = @actions - ACTIONS
        raise ArgumentError, "unknown actions: #{unknown.join(' ')}" unless unknown.empty?

        @ledger = ledger
        @env = env
        @browser_factory = browser_factory
        @root = root || Dir.mktmpdir("master-computer-")
        @owned_root = root.nil?
        @state = :new
        @recovered = false
      end

      def launch
        raise Error, "browser automation prohibited on production" if ProductionHost.detected?(env: @env)
        return self unless @state == :new

        FileUtils.mkdir_p(@root)
        @user_data_dir = File.realpath(@root)
        @browser = factory.call(BROWSER_OPTIONS.merge("user-data-dir" => @user_data_dir))
        @page = @browser.create_page
        @state = :open
        self
      end

      def open? = @state == :open
      def interrupted? = @state == :interrupted
      def recovered? = @recovered

      def close
        browser, page = @browser, @page
        @browser = @page = nil
        @state = :closed
        page&.close
        browser&.quit
        Session.release(name)
        FileUtils.rm_rf(@user_data_dir) if @owned_root && @user_data_dir
        nil
      end

      # Every action crosses this gate: the action must exist, be in scope
      # and reach an open session; an interrupted session relaunches first.
      # Refusals and failures are receipts, not exceptions.
      def dispatch(action, **arguments)
        action = action.to_s
        return refuse(action, "unknown action") unless ComputerUse::ACTIONS.include?(action)
        return refuse(action, "action outside session scope") unless @actions.include?(action)
        relaunch if interrupted?
        return refuse(action, "session is #{@state}") unless open?

        send(action, **arguments)
      rescue StaleElement => e
        inconclusive(action, "stale element: #{e.message}")
      rescue Error, ArgumentError, URI::Error => e
        inconclusive(action, "#{e.class}: #{e.message}")
      rescue StandardError => e
        INTERRUPTING.match?(e.class.name) ? interrupted(action, e) : inconclusive(action, "#{e.class}: #{e.message}")
      end

      def navigate(url:, expect: nil)
        origin = ComputerUse.origin_of(url)
        return refuse("navigate", "origin outside session scope: #{origin}") unless @origins.include?(origin)

        @page.go_to(url)
        final = @page.current_url.to_s
        unless final.empty? || @origins.include?(ComputerUse.origin_of(final))
          @page.close
          return inconclusive("navigate", "navigation left the allowed origins: #{final}")
        end

        settled = postcondition(expect)
        record("navigate", ok: settled != false, before: url, after: final,
               output: summary(expect), verification: ("postcondition" if expect))
      end

      def screenshot(path:)
        guard_target(path)
        apply_redaction
        @page.screenshot(path: path, full: false)
        bytes = File.binread(path)
        record("screenshot", ok: true, before: Digest::SHA256.hexdigest(bytes),
               output: "screenshot #{bytes.size} bytes")
      ensure
        remove_redaction
      end

      def read_tree
        tree = ComputerUse.redact_tree(ComputerUse.normalize_tree(tree_command))
        record("read_tree", ok: true, output: "#{tree.size} nodes #{Digest::SHA256.hexdigest(JSON.generate(tree))}")
      end

      def click(target:, expect: nil)
        act_on_target("click", target, expect) do |x, y|
          mouse("mousePressed", x, y)
          mouse("mouseReleased", x, y)
        end
      end

      def type(target:, text:, expect: nil)
        raise ArgumentError, "text to type is required" if text.to_s.empty?
        raise ArgumentError, "text to type exceeds #{MAX_TYPE} characters" if text.to_s.size > MAX_TYPE

        act_on_target("type", target, expect) do |x, y|
          mouse("mousePressed", x, y)
          mouse("mouseReleased", x, y)
          @page.command("Input.insertText", text: text.to_s)
        end
      end

      def scroll(x: 0, y: 0, down: true, amount: 3, expect: nil)
        amount = amount.to_i.clamp(1, MAX_WHEEL)
        @page.command("Input.dispatchMouseEvent", type: "mouseWheel", x: x.to_i, y: y.to_i,
                                                  deltaX: 0, deltaY: (down ? amount : -amount) * WHEEL_TICK)
        settled = postcondition(expect)
        record("scroll", ok: settled != false, output: summary(expect),
               verification: ("postcondition" if expect))
      end

      private

      def factory
        @browser_factory || ->(options) {
          require "ferrum"
          Ferrum::Browser.new(headless: true, timeout: 60, browser_options: options)
        }
      end

      def relaunch
        FileUtils.rm_rf(@user_data_dir) if @owned_root && @user_data_dir
        @state = :new
        @recovered = true
        launch
      end

      def tree_command
        @page.command("Accessibility.enable")
        @page.command("Accessibility.getFullAXTree")
      end

      # Resolve a role+name target from a fresh redacted tree, place it and
      # act. A stale backend node costs one re-resolution before the action
      # is reported stale.
      def act_on_target(action, target, expect)
        node, attempts = resolve(target), 1
        begin
          x, y = place(node)
          yield x, y
        rescue StaleElement
          raise StaleElement, "target stayed stale after re-resolution" if (attempts += 1) > 2

          node = resolve(target)
          retry
        end
        settled = postcondition(expect)
        record(action, ok: settled != false, subject: "#{target[:role]} #{target[:name]}",
               output: summary(expect, attempts), verification: ("postcondition" if expect))
      end

      def resolve(target)
        raise ArgumentError, "target needs role and name" unless target.is_a?(Hash) && target[:role] && target[:name]

        tree = ComputerUse.redact_tree(ComputerUse.normalize_tree(tree_command))
        node = tree.find do |candidate|
          candidate[:role] == target[:role].to_s && candidate[:name] == target[:name].to_s && !candidate[:ignored]
        end
        raise StaleElement, "no live node for #{target[:role]} #{target[:name]}" if node.nil? || node[:backend_node_id].nil?

        node
      end

      def place(node)
        begin
          quads = @page.command("DOM.getContentQuads", backendNodeId: node[:backend_node_id])
        rescue StandardError => e
          # A detached backend node is a stale element, not a dead browser:
          # re-resolve once from a fresh tree before reporting it stale.
          raise StaleElement, "backend node detached" if e.class.name.include?("NodeNotFound")

          raise
        end
        points = Array(quads && quads["quads"]).first
        raise StaleElement, "no layout box for #{node[:role]} #{node[:name]}" unless points.is_a?(Array) && points.size >= 8

        xs = points.each_slice(2).map(&:first)
        ys = points.each_slice(2).map(&:last)
        [(xs.sum / xs.size).round, (ys.sum / ys.size).round]
      end

      def mouse(type, x, y)
        @page.command("Input.dispatchMouseEvent", type: type, x: x, y: y, button: "left", clickCount: 1)
      end

      # An expectation names state the page must show after a consequential
      # action: a URL fragment, a present or gone role+name, or focus. The
      # action receipt carries the verdict; a refuted expectation fails it.
      def postcondition(expect)
        return nil unless expect

        tree = ComputerUse.redact_tree(ComputerUse.normalize_tree(tree_command))
        names = tree.select { |node| !node[:ignored] }.map { |node| [node[:role], node[:name]] }
        if expect[:url]
          @page.current_url.to_s.include?(expect[:url].to_s)
        elsif expect[:exists]
          names.include?([expect[:exists][:role].to_s, expect[:exists][:name].to_s])
        elsif expect[:gone]
          !names.include?([expect[:gone][:role].to_s, expect[:gone][:name].to_s])
        elsif expect[:focused]
          tree.any? { |node| !node[:ignored] && node[:role] == expect[:focused][:role].to_s &&
                               node[:name] == expect[:focused][:name].to_s }
        else
          raise ArgumentError, "expect needs url, exists, gone or focused"
        end
      end

      def summary(expect, attempts = 1)
        note = attempts > 1 ? " after recovery from a stale element" : ""
        if expect
          key, value = expect.first
          value = value.is_a?(Hash) ? "#{value[:role]} #{value[:name]}" : value
          "postcondition #{key} #{value}#{note}"
        else
          "done#{note}"
        end
      end

      def apply_redaction
        @page.command("Runtime.evaluate", expression: <<~JS)
          (() => { let s = document.getElementById("#{REDACT_STYLE_ID}");
            if (!s) { s = document.createElement("style"); s.id = "#{REDACT_STYLE_ID}"; document.head.appendChild(s); }
            s.textContent = "input, textarea { color: transparent !important; caret-color: transparent !important; }"; })()
        JS
      end

      def remove_redaction
        return unless open?

        @page.command("Runtime.evaluate", expression: <<~JS)
          (() => { const s = document.getElementById("#{REDACT_STYLE_ID}"); if (s) s.remove(); })()
        JS
      rescue StandardError
        nil
      end

      def guard_target(path)
        raise ArgumentError, "screenshot path must be absolute" unless path.to_s.start_with?("/")
        raise ArgumentError, "screenshot path exists or is a symlink" if File.exist?(path) || File.symlink?(path)
        raise ArgumentError, "screenshot directory is a symlink" if File.symlink?(File.dirname(path))

        FileUtils.mkdir_p(File.dirname(path))
      end

      def refuse(action, reason)
        record(action, ok: false, status: "REFUSED", output: reason)
      end

      def inconclusive(action, reason)
        record(action, ok: false, status: "INCONCLUSIVE", output: reason)
      end

      # Only these ferrum shapes mean the browser itself died; anything else
      # is an action-level failure and never kills the session.
      INTERRUPTING = /DeadBrowser|ProcessTimeout|BrowserClosed|ProcessCrashed/.freeze

      # A ferrum-shaped death marks the session interrupted; the next
      # dispatch relaunches in a fresh disposable dir and says so.
      def interrupted(action, error)
        @browser&.quit
        @browser = @page = nil
        @state = :interrupted
        record(action, ok: false, status: "INCONCLUSIVE",
               output: "session interrupted: #{error.class}: #{error.message}")
      end

      def record(action, **fields)
        fields.reject! { |_, value| value.nil? }
        @ledger.record(tool: "computer", target: "#{name}:#{action}", **fields)
      end
    end

    # The macOS alternative rides the platform Accessibility API through a
    # pinned osascript translation when the host offers it; anywhere else it
    # reports unavailable instead of pretending. Same receipt discipline.
    class MacosAccessibility
      ACTIONS = %w[click type scroll].freeze
      TIMEOUT = 20

      def initialize(runner: ProcessRunner, env: ENV, ledger: Ledger.new, platform: RbConfig::CONFIG["host_os"],
                     osascript: "osascript")
        @runner = runner
        @env = env
        @ledger = ledger
        @host = platform.to_s
        @osascript = osascript
      end

      def available?
        @host.start_with?("darwin") && Sandbox.executable?(@osascript)
      end

      def dispatch(action, **arguments)
        action = action.to_s
        return refuse(action, "unknown action") unless ACTIONS.include?(action)
        return inconclusive(action, "macOS Accessibility unavailable on this host") unless available?

        begin
          script = translate(action, **arguments)
        rescue ArgumentError => e
          return inconclusive(action, e.message)
        end

        output, status = @runner.capture([@osascript, "-e", script], cwd: Dir.tmpdir, timeout: TIMEOUT)
        record(action, ok: status.zero?, status: status.zero? ? "PASS" : "INCONCLUSIVE",
               output: output.to_s, exit: status)
      end

      private

      def translate(action, **arguments)
        case action
        when "click"
          %(tell application "System Events" to click at {#{Integer(arguments.fetch(:x))}, #{Integer(arguments.fetch(:y))}})
        when "type"
          %(tell application "System Events" to keystroke #{AppleScript.string(arguments.fetch(:text))})
        when "scroll"
          code = arguments.fetch(:down, true) ? 121 : 116
          %(tell application "System Events" to key code #{code})
        end
      rescue ArgumentError, TypeError, KeyError
        raise ArgumentError, "action needs x and y" if action == "click"
        raise ArgumentError, "action needs text" if action == "type"
      end

      def refuse(action, reason)
        record(action, ok: false, status: "REFUSED", output: reason)
      end

      def inconclusive(action, reason)
        record(action, ok: false, status: "INCONCLUSIVE", output: reason)
      end

      def record(action, **fields)
        @ledger.record(tool: "computer", target: "macos:#{action}", **fields)
      end

      # AppleScript string literals, not Ruby inspect; block gsub keeps the
      # replacements literal.
      module AppleScript
        module_function

        def string(text)
          '"' + text.to_s.gsub("\\") { "\\\\" }.gsub('"') { '\\"' } + '"'
        end
      end
    end
  end
end
