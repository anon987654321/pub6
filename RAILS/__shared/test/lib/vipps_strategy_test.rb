# frozen_string_literal: true

require "minitest/autorun"
require "omniauth-oauth2"
require_relative "../../lib/omniauth/strategies/vipps"

# A Vipps sign-in is only as good as the subject its userinfo names: without
# one, every failed callback used to share a single empty uid.
class VippsStrategyTest < Minitest::Test
  Response = Struct.new(:parsed)
  Token = Struct.new(:body) do
    def get(_path) = Response.new(body)
  end

  def strategy(body)
    OmniAuth::Strategies::Vipps.new(nil).tap { |vipps| vipps.access_token = Token.new(body) }
  end

  def test_userinfo_without_a_subject_fails_the_sign_in
    [nil, {}, { "email" => "kari@example.no" }, { "sub" => "" }, "not json"].each do |body|
      assert_raises(OmniAuth::Strategies::OAuth2::CallbackError, body.inspect) { strategy(body).raw_info }
    end
  end

  def test_the_subject_becomes_the_uid
    assert_equal "sub-1", strategy({ "sub" => "sub-1" }).uid
    assert_equal "user-2", strategy({ "userId" => "user-2" }).uid
  end
end
