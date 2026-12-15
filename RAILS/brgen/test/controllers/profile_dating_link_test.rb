# frozen_string_literal: true

require "test_helper"

# That a person dates here is theirs to tell. Their profile page showed every
# visitor a link to their dating profile.
class ProfileDatingLinkTest < ActionDispatch::IntegrationTest
  setup do
    Brgen::CitySeed.sync! if City.table_exists?
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @dater = person("pd_dater")
    Dating::Profile.new(user: @dater, age: 30, bio: "hei", gender: "woman", looking_for: "man").save!(validate: false)
    host! "brgen.no"
  end

  teardown { ActsAsTenant.current_tenant = nil }

  def person(handle)
    handle = "#{handle}_#{SecureRandom.hex(3)}"
    User.strict_loading(false).create!(email_address: "#{handle}@brgen.no", password: "password123", username: handle,
                                       guest: false, city: @city)
  end

  def dating_links = css_select("main a, article a").count { |link| link["href"].to_s.match?(%r{\Ahttps?://dating\.}) }

  test "a visitor sees nothing of it and the person does" do
    get user_path(@dater)
    assert_response :success
    assert_equal 0, dating_links

    post session_path, params: { email_address: @dater.email_address, password: "password123" }
    get user_path(@dater)
    assert_response :success
    assert_operator dating_links, :>, 0
  end
end
