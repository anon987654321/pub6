# frozen_string_literal: true

require "test_helper"

# bsdports includes Shared::VisitCounting through the shared application setup,
# so its database needs the table the counter increments.
class VisitCountTest < ActiveSupport::TestCase
  test "a page view is counted once per route and day" do
    2.times { Shared::VisitCount.record(app: "app", host: "bsdports.org", route: "ports#index", day: Date.current) }

    assert_equal 2, Shared::VisitCount.find_by!(host: "bsdports.org", route: "ports#index").count
  end
end
