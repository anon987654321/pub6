# frozen_string_literal: true

require_relative "render"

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
end
