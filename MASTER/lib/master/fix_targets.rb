# frozen_string_literal: true

require_relative "fix"
require_relative "refinements"
require_relative "repair_journal"

module Master

  # One short list, moved through with the arrow keys or j/k and confirmed with
  # enter. A dumb terminal gets the same rows as numbered text, so the caller
  # never has to know whether a human is watching.
  class Chooser
    Row = Struct.new(:label, :detail, :value, :leads, keyword_init: true) do
      def to_s = [label, detail].compact.join("  ")
    end

    UP = ["\e[A", "\eOA", "k"].freeze
    DOWN = ["\e[B", "\eOB", "j"].freeze
    SELECT = ["\r", "\n"].freeze
    QUIT = ["q", "\u0003", "\e"].freeze
    HINT = "j/k or arrows move · enter select · q quit"

    # One aligned row, so a printed list and a drawn list read the same.
    def self.width(rows) = rows.map { |row| row.label.to_s.length }.max.to_i
    def self.line(row, width) = format("  %-#{width}s  %s", row.label, row.detail.to_s).rstrip

    def initialize(title:, rows:, input: $stdin, output: $stdout, env: ENV)
      @title = title
      @rows = rows
      @input = input
      @output = output
      @env = env
    end

    def choose
      return nil if @rows.empty?

      interactive? ? pick : numbered
    end

    private

    def interactive?
      @env["TERM"].to_s != "dumb" && @input.respond_to?(:tty?) && @input.tty? &&
        @output.respond_to?(:tty?) && @output.tty?
    end

    def pick
      index = 0
      draw(index)
      while (key = read_key)
        case key
        when *UP then index = (index - 1) % @rows.size
        when *DOWN then index = (index + 1) % @rows.size
        when *SELECT then return finish(@rows[index].value)
        when *QUIT then return finish(nil)
        when /\A[1-9]\z/ then index = key.to_i - 1 if key.to_i <= @rows.size
        end
        draw(index)
      end
      finish(nil)
    end

    def numbered
      @output.puts("  #{@title}")
      @rows.each_with_index { |row, i| @output.puts("  #{i + 1}. #{row}") }
      @output.print("  choose [1-#{@rows.size}, enter for 1, q to quit]: ")
      answer = @input.gets.to_s.strip
      return nil if answer.match?(/\Aq(uit)?\z/i)

      index = answer.empty? ? 0 : answer.to_i - 1
      index.between?(0, @rows.size - 1) ? @rows[index].value : nil
    end

    def draw(index)
      @output.print("\e[#{@rows.size + 3}A") if @drawn
      @output.print("#{title_line}\e[K\n\n")
      @rows.each_with_index { |row, i| @output.print("#{row_line(row, i == index)}\e[K\n") }
      @output.print("#{hint_line}\e[K\n")
      @drawn = true
    end

    def finish(value)
      @output.print("\n")
      value
    end

    def title_line = "  #{paint(@title, '1')}"
    def hint_line = "  #{paint(HINT, '2')}"

    def row_line(row, selected)
      text = self.class.line(row, label_width)
      selected ? paint(text, "7") : text
    end

    def label_width = self.class.width(@rows)

    def read_key
      @input.raw do
        char = @input.getch
        return nil if char.nil?
        return char unless char == "\e"

        sequence = +char
        2.times { sequence << (@input.wait_readable(0.02) ? @input.getch.to_s : "") }
        sequence
      end
    end

    def paint(text, colour)
      # The hue gates live in Render: one policy for every painted surface,
      # and one interpolation that actually emits the requested SGR code.
      Render.paint(text, colour, output: @output, env: @env)
    end
  end

  # The two choices a repair run needs before it starts: which tree, and which
  # model answers. Both lists stay cheap to build and honest when the host has
  # nothing to offer.
  module FixTargets
    ALL = "all"

    def self.rows(root:, state_dir: nil, leads: false)
      unfinished = unfinished_mission(state_dir)
      Fix::TREES.map do |tree|
        detail, count = detail(root, tree, unfinished, leads: leads)
        Chooser::Row.new(label: tree, detail: detail, value: tree, leads: count)
      end + [Chooser::Row.new(label: ALL, detail: detail(root, ALL, unfinished, leads: leads).first, value: ALL)]
    end

    # Returns the row's text and the lead count when it was measured, so a
    # machine reader gets the number instead of parsing prose.
    def self.detail(root, tree, unfinished, leads: false)
      if unfinished && unfinished[:scope].include?(tree)
        return ["unfinished at #{unfinished[:phase]}, #{age(unfinished[:updated])}", nil]
      end
      return ["every tree, each its own mission", nil] if tree == ALL
      return [count(root, tree), nil] unless leads

      found = lead_count(root, tree)
      return ["#{count(root, tree)}, leads unknown", nil] if found.nil?

      ["#{count(root, tree)}, #{found} leads#{'+' if found >= Refinements::MAX_LEADS}", found]
    end

    # Discovery is the slow part: a tree with thousands of files takes seconds.
    # The listing asks for it only when the operator does.
    def self.lead_count(root, tree)
      Refinements.discover(root: root, paths: [tree], limit: Refinements::MAX_LEADS).size
    rescue StandardError
      nil
    end

    # The last durable checkpoint, when it is not finished. Reading it takes no
    # lease, so a preview can never disturb the mission it describes.
    def self.unfinished_mission(state_dir)
      return nil unless state_dir

      state = RepairJournal.unfinished(base: state_dir)
      return nil unless state

      { scope: Fix.scope_of(state["args"]), phase: state["interrupted_phase"] || state["phase"],
        updated: state["updated"] }
    rescue RepairJournal::Error, SystemCallError
      nil
    end

    def self.age(updated, now: Time.now)
      return "unknown time" unless updated

      seconds = (now - Time.iso8601(updated)).round
      return "just now" if seconds < 60
      return "#{seconds / 60}m ago" if seconds < 3600
      return "#{seconds / 3600}h ago" if seconds < 86_400

      "#{seconds / 86_400}d ago"
    rescue ArgumentError
      "unknown time"
    end

    def self.count(root, tree)
      output, status = ProcessRunner.capture(["git", "-C", root, "ls-files", "--", tree], cwd: root, timeout: 5)
      return "#{output.lines.size} files" if status.zero?

      "#{Dir.glob(File.join(root, tree, "**", "*")).count { |path| File.file?(path) }} files"
    rescue SystemCallError
      "unknown files"
    end

    # Only specs this host can actually run: the configured model, the local
    # models it names, and the ones already installed beside it.
    def self.endpoint_rows(env: ENV, provider: nil, installed: nil)
      specs = [provider&.label, env["MASTER_MODEL"], *env["MASTER_LOCAL_MODELS"].to_s.split(/[,\s]+/)]
      specs.concat(installed || Provider.installed_local_models)
      specs.filter_map { |spec| spec.to_s.strip }.uniq.reject(&:empty?).map do |spec|
        Chooser::Row.new(label: spec, detail: endpoint_detail(spec, env, provider), value: spec)
      end
    end

    def self.endpoint_detail(spec, env, provider)
      return "configured" if (provider.respond_to?(:label) && provider.label == spec) ||
                             env["MASTER_MODEL"].to_s.strip == spec
      return "configured locally" if env["MASTER_LOCAL_MODELS"].to_s.split(/[,\s]+/).include?(spec)

      "installed locally"
    end
  end

  # Asks for the target, then for the model only when the host really offers a
  # choice. Returns [scope, env], or nil when the operator quits.
  class FixSelection
    def initialize(root:, env: ENV, input: $stdin, output: $stdout, provider: nil, installed: nil, state_dir: nil)
      @root = root
      @env = env
      @input = input
      @output = output
      @provider = provider
      @installed = installed
      @state_dir = state_dir
    end

    def choose
      target = ask("repair", FixTargets.rows(root: @root, state_dir: @state_dir))
      return nil unless target

      endpoints = FixTargets.endpoint_rows(env: @env, provider: @provider, installed: @installed)
      return [[target], @env] if endpoints.size < 2

      spec = ask("endpoint", endpoints)
      [[target], spec ? @env.merge("MASTER_MODEL" => spec) : @env]
    end

    private

    def ask(title, rows)
      Chooser.new(title: title, rows: rows, input: @input, output: @output, env: @env).choose
    end
  end

  # Deterministic plain-text views of the canonical design surface. Rendering
  # a report never depends on a browser, a screenshot or a second palette.
  module Render
    TOKENS = File.expand_path("../../data/tokens.yml", __dir__)

    module_function

    def toolkit(path = TOKENS)
      surface = YAML.safe_load_file(path, aliases: true).fetch("tokens").fetch("report_surface")
      palette = surface.fetch("palette")
      constraints = surface.fetch("constraints")
      "surface=#{surface.fetch("name")} canvas=#{palette.fetch("canvas")} " \
        "ink=#{palette.fetch("ink")} rule=#{palette.fetch("rule")} dim=#{palette.fetch("dim")} " \
        "font=#{surface.dig("typography", "family")} max_colors=#{constraints.fetch("max_colors_per_screen")} " \
        "decoration=#{constraints.fetch("decoration")} variants=#{surface.fetch("variants")}"
    end

    # The one hue policy for terminal rendering: colour needs a TTY, a
    # working TERM and no NO_COLOR objection. Chooser consumes this; no
    # painted surface re-derives the gates. The reserved hues live in
    # data/tokens.yml signal_reservations, never at a call site.
    def paint(text, code, output: $stdout, env: ENV)
      tty = output.respond_to?(:tty?) && output.tty?
      plain = !tty || env["TERM"].to_s.empty? || env["TERM"] == "dumb" || env.key?("NO_COLOR")
      return text if plain

      "\e[#{code}m#{text}\e[0m"
    end
  end
end
