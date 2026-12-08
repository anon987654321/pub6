# frozen_string_literal: true

require "test_helper"

# amber.sh is an entrypoint into MASTER's read-only release admission
# (25d1faf): it names amber, delegates to RAILS/deploy.sh and never runs the
# legacy mutation pipeline or installs a bundle itself.
class AmberScriptTest < ActiveSupport::TestCase
  SCRIPT = Rails.root.join("amber.sh")

  test "entrypoint delegates amber to the shared plan-only deploy" do
    content = SCRIPT.read

    assert_includes content, %(exec zsh "${0:a:h:h}/deploy.sh" amber)
    assert_includes content, "plan only"
    refute_includes content, "%APP_NAME%"
  end

  test "entrypoint mutates nothing itself" do
    content = SCRIPT.read

    refute_includes content, "deploy_tracked_app"
    refute_includes content, "bundle install"
    refute_match(/\b(ssh|scp|rsync|doas)\b/, content)
  end
end
