# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class SeedsTest < ActiveSupport::TestCase
  test "a production seed keeps reference data and creates no account" do
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      assert_no_difference -> { User.count } do
        load Rails.root.join("db/seeds.rb").to_s
      end
    end
    assert Crisis.exists?(title: "Kirkens SOS")
    assert Category.exists?(slug: "mat")
  end
end
