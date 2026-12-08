# frozen_string_literal: true

require "minitest/autorun"

# Every app's Rails module is App, so nothing can learn which app it is from the
# module name: brgen's legal pages once rendered bsdports' ports-catalogue terms
# that way (council finding, 2026-12-08). An app whose module is App names itself
# in config.x.legal_app_key, and the name is its own directory.
class AppIdentityContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_an_app_named_app_names_itself
    configs = Dir[File.join(ROOT, "*", "config", "application.rb")]
    generic = configs.select { |path| File.read(path).match?(/^module App$/) }
    refute_empty generic

    generic.each do |path|
      app = File.basename(File.dirname(File.dirname(path)))
      assert_includes File.read(path), %(config.x.legal_app_key = "#{app}"), "#{app} does not name itself"
    end
  end
end
