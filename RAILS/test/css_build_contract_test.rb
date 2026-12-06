# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "../../MASTER/tools/rails/build_all_css"

class CssBuildContractTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    file = File.join(@root, "brgen", RailsCss::ENTRY)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, ":root {}")
    file = File.join(@root, RailsCss::TOKENS)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, DesignTokens.static_tokens_css)
    RailsCss::FONTS.each do |name|
      file = File.join(@root, "__shared/public/fonts", name)
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "fixture")
    end
  end

  def teardown = FileUtils.remove_entry(@root)

  def write_output
    file = File.join(@root, "brgen", RailsCss::OUTPUT)
    FileUtils.mkdir_p(File.dirname(file))
    social = DesignTokens.load.fetch("social")
    File.write(file, ":root{--text:#{social.fetch('text')};--accent:#{social.fetch('accent')};}")
  end

  def test_unknown_app_and_missing_output_cannot_pass
    assert_equal 1, RailsCss.run(%w[--check --app absent], root: @root)
    assert_equal 1, RailsCss.run(%w[--check --app brgen], root: @root)
  end

  def test_check_does_not_launch_compiler
    write_output
    runner = Object.new
    def runner.capture(*) = raise("check must not launch a compiler")
    assert_equal 0, RailsCss.run(%w[--check --app brgen], root: @root, runner: runner)
  end

  def test_failed_compiler_cannot_borrow_existing_artifact
    write_output
    runner = Object.new
    def runner.capture(*) = ["fixture compiler failure", 1]
    assert_equal 1, RailsCss.run(%w[--app brgen], root: @root, runner: runner)
  end
end
