# frozen_string_literal: true

require_relative "helper"
require "tmpdir"

class TestScanCapabilitySkips < Minitest::Test
  def test_scan_records_capability_skips_by_name
    Dir.mktmpdir do |root|
      File.write(File.join(root, "note.rb"), "x = 1\n")
      scan = Master::Scan.new(%w[note.rb], root: root).run
      assert_kind_of Array, scan.capability_skips
      # Every name is a known capability key.
      scan.capability_skips.each do |name|
        assert_includes Master::Capabilities.names, name
      end
      # Missing capabilities are exactly those Capabilities.missing reports.
      assert_equal Master::Capabilities.missing(Master::Capabilities.names).sort,
                   scan.capability_skips.sort
    end
  end

  def test_scan_result_names_capability_skips_in_reason
    cli = Object.new
    cli.extend(Master::InspectionCommands)
    def cli.root; @root; end
    def cli.io; @io; end
    def cli.env; {}; end
    scan = Object.new
    def scan.findings; []; end
    def scan.skipped; {}; end
    def scan.files; %w[a.rb]; end
    def scan.binaries; {}; end
    def scan.declared; {}; end
    def scan.capability_skips; %w[zsh vips]; end

    # Minimal double for Log
    log_lines = []
    Master::Log.stub(:out, ->(*args, **kwargs) { log_lines << args }) do
      # Use the module method via a binding
    end

    # Direct exercise of the reason string construction by calling scan_result
    # on a simple object that mixes in the module with stubs.
    host = Class.new do
      include Master::InspectionCommands
      attr_accessor :root, :io, :env
      def initialize
        @root = "."
        @io = StringIO.new
        @env = {}
      end
    end.new

    result = host.scan_result(scan)
    assert_includes result.reason, "capability-skips: zsh,vips"
    assert_equal "PASS", result.status
  end
end
