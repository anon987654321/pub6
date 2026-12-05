# frozen_string_literal: true

require_relative "helper"

# The growth limit. Raising a number here is a deliberate, reviewed decision.
class TestBudget < Minitest::Test
  RUNTIME_LINES = 3_000
  RUNTIME_FILES = 25

  def runtime_files
    Dir[File.join(Master::ROOT, "{lib,bin}", "**", "*")].select { |f| File.file?(f) }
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
