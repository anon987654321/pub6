# frozen_string_literal: true

require_relative "helper"
require "open3"

class TestBootSmoke < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_fix_container_boots_against_a_disposable_repository
    _out, err, status = Open3.capture3(File.join(ROOT, "MASTER", "bin", "ruby"),
                                      File.join(ROOT, "MASTER", "tools", "boot_smoke.rb"), chdir: ROOT)
    assert status.success?, err
  end
end
