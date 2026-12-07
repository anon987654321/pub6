# frozen_string_literal: true

require_relative "helper"
require_relative "../tools/rails/build_all_css"

class BuildAllCssTest < Minitest::Test
  def test_design_token_check_and_sync_share_the_same_comparison
    data = { "shared_chrome" => { "color_success" => "#abc", "color_warning" => "#def", "color_info" => "#fff" } }
    Dir.mktmpdir do |dir|
      path = File.join(dir, "tokens.scss")
      original = ":root { --color-success: #000; --color-warning: #111; }\n"
      File.write(path, original)
      DesignTokens.stub(:load, data) do
        DesignTokens.stub(:all_scss_files, [path]) do
          assert_equal 2, DesignTokens.dialect_token_drift.size
          assert_equal original, File.read(path)
          assert_equal 2, DesignTokens.sync_dialect_tokens!.size
          assert_equal ":root { --color-success: #abc; --color-warning: #def; }\n", File.read(path)
          assert_empty DesignTokens.dialect_token_drift
          assert_empty DesignTokens.sync_dialect_tokens!
        end
      end
    end
  end

  def test_build_refuses_every_host_the_production_detector_names
    test = self
    runner = Object.new
    runner.define_singleton_method(:capture) { |*| test.flunk "build ran on a production host" }
    Socket.stub(:gethostname, "brgen.no") do
      _, err = capture_io { assert_equal 1, RailsCss.run([], runner: runner) }
      assert_includes err, "css0: CSS builds prohibited on production"
    end
  end
end
