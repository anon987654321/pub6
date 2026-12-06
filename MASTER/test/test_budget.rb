# frozen_string_literal: true

require_relative "helper"

# The growth limit. Raising a number here is a deliberate, reviewed decision.
class TestBudget < Minitest::Test
  RUNTIME_LINES = 3_000
  RUNTIME_FILES = 25

  def runtime_files
    # The runtime is the distilled v6 core: lib/master, its entry lib/master.rb
    # and bin. The support libraries restored from pub5 alongside the checks
    # tree (lib/io, lib/operator, lib/gap.rb) are not runtime: they exist so
    # the checks and tools can run, and counting them here would make the
    # budget measure the QA surface rather than the runtime it exists to cap.
    Dir[File.join(Master::ROOT, "{lib/master,bin}", "**", "*")]
      .select { |f| File.file?(f) }
      .push(File.join(Master::ROOT, "lib/master.rb"))
  end

  def test_runtime_stays_within_its_line_budget
    lines = runtime_files.sum { |f| File.foreach(f).count }
    assert lines <= RUNTIME_LINES, "runtime is #{lines} lines; budget #{RUNTIME_LINES}"
  end

  def test_runtime_stays_within_its_file_budget
    assert runtime_files.size <= RUNTIME_FILES, "runtime has #{runtime_files.size} files; budget #{RUNTIME_FILES}"
  end

  def test_runtime_has_no_gem_dependencies
    refute File.exist?(File.join(Master::ROOT, "Gemfile")), "the runtime uses only Ruby's standard library"
  end
end
