# frozen_string_literal: true

require_relative "helper"
require "open3"
require "rbconfig"

class TestBootSmoke < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_fix_container_boots_against_a_disposable_repository
    _out, err, status = Open3.capture3(RbConfig.ruby, File.join(ROOT, "MASTER", "tools", "boot_smoke.rb"), chdir: ROOT)
    assert status.success?, err
  end

  def test_git_hooks_boot_the_smoke_with_the_running_interpreter
    # 2026-12-17: pre-commit and pre-push spawned MASTER/bin/ruby, which no
    # checkout ships, so the boot gate died with Errno::ENOENT instead of
    # booting MASTER. pre-commit was fixed upstream; this keeps both honest.
    %w[.githooks/pre-commit .githooks/pre-push].each do |hook|
      source = File.read(File.join(ROOT, hook))
      assert_includes source, "RbConfig.ruby", "#{hook} must run the smoke with the interpreter running the hook"
      refute_match(/File\.join\([^)]*"bin",\s*"ruby"/, source, "#{hook} spawns a phantom MASTER/bin/ruby")
    end
  end
end
