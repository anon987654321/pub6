# frozen_string_literal: true

require_relative "helper"
require "open3"

# The device installer is the only sanctioned way to provision MASTER on
# Termux — the runtime never installs packages (Mobile owns a foreground
# launcher, not a package manager). These tests hold the script to the
# contract the runtime assumes: POSIX sh, canonical origin, refuses to run
# outside Termux, verifies the boot receipt, and never pipes downloads.
class TestDeviceInstall < Minitest::Test
  SCRIPT = File.expand_path("../tools/device/termux_install.sh", __dir__)

  def test_script_exists_and_parses_as_posix_sh
    assert File.file?(SCRIPT), "tools/device/termux_install.sh is missing"
    _out, err, status = Open3.capture3("sh", "-n", SCRIPT)
    assert status.success?, "termux_install.sh is not valid POSIX sh: #{err}"
  end

  def test_refuses_to_run_outside_termux_before_any_package_call
    _out, err, status = Open3.capture3("sh", SCRIPT)
    refute status.success?, "the installer must refuse outside Termux"
    assert_includes err, "run this inside Termux"
  end

  def test_pins_the_canonical_repository_and_the_runtime_boundaries
    text = File.read(SCRIPT)
    assert_includes text, "https://github.com/anon987654321/pub6.git"
    assert_includes text, "refusing to install as root", "no root installs on a device"
    assert_includes text, "must be below Termux HOME", "install path stays inside HOME"
    assert_includes text, "--use-system-libraries", "nokogiri binds the Termux libxml2"
    assert_includes text, "bin/master status", "the installer verifies the boot receipt"
    refute_includes text, "curl", "the installer must not pipe downloads into a shell"
  end
end
