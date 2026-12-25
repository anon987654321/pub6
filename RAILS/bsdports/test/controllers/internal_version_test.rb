# frozen_string_literal: true

require "test_helper"
require_relative "../../../__shared/test/internal_token"

# /internal/version is the one place that says which commit the serving
# process booted, behind the same shared token as /internal/status.
class InternalVersionTest < ActionDispatch::IntegrationTest
  include InternalToken

  def setup
    install_internal_token!
  end

  def teardown
    restore_internal_token!
  end

  def test_version_reports_the_running_revision_behind_the_token
    get internal_version_path, headers: { "X-Internal-Token" => TOKEN }

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal "bsdports", body.fetch("app")
    assert_predicate body.fetch("revision"), :present?
  end

  def test_version_refuses_a_caller_without_a_token
    get internal_version_path

    assert_response :unauthorized
  end

  def test_version_refuses_a_wrong_token
    get internal_version_path, headers: { "X-Internal-Token" => "not-the-token" }

    assert_response :unauthorized
  end
end
