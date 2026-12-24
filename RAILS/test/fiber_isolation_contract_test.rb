# frozen_string_literal: true

require "minitest/autorun"

# Falcon runs many requests on one thread. Each app says so itself, because the
# gem's own switch depends on which of Rails and Falcon was loaded first.
class FiberIsolationContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_each_app_keeps_request_state_per_fiber
    %w[amber brgen bsdports].each do |app|
      source = File.read(File.join(ROOT, app, "config/application.rb"), encoding: "UTF-8")
      assert_match(/^\s*config\.active_support\.isolation_level = :fiber$/, source, app)
    end
  end

  def test_each_browser_driver_takes_the_shared_options
    Dir[File.join(ROOT, "{amber,brgen,bsdports}/test/**/*.rb")].each do |path|
      source = File.read(path, encoding: "UTF-8")
      drivers = source.scan(/^\s*(?:base\.)?driven_by :selenium/).size
      assert_equal drivers, source.scan("SharedChromeOptions.apply(options)").size, path.delete_prefix("#{ROOT}/")
    end
  end
end
