# frozen_string_literal: true

require "test_helper"

class SyntheticContentTest < ActiveSupport::TestCase
  setup do
    Brgen::CitySeed.sync!
    @city = City.find_by!(domain: "brgen.no")
    ActsAsTenant.current_tenant = @city
    @resident = person("kari@example.no", "kari_real")
    @invented = person("emilie_floyen@brgen.no", "emilie_floyen")
    @community = Community.create!(slug: "byen", name: "Byen", city: @city, user: @resident)
  end

  teardown { ActsAsTenant.current_tenant = nil }

  test "only a seeder's own accounts match" do
    matches = ->(email, username, origin = nil) { Brgen::SyntheticContent.account?(seed_origin: origin, email:, username:) }

    assert matches.("emilie_floyen@brgen.no", "emilie_floyen")
    assert matches.("seed12@huels.com", "ola_hansen_12")
    assert matches.("seed_oslo_3@oshlo.no", "ida_berg_4_oslo")
    assert matches.("reddit-seed@brgen.no", "community")
    # The stamp settles a row whatever name and address it carries.
    assert matches.("kari@brgen.no", "kari_med_bil", "city_seed")
    refute matches.("seed12@gmail.com", "plantelskeren")
    refute matches.("seedling@example.no", "seedling")
    refute matches.("emilie@example.no", "emilie_floyen")
  end

  test "invented posts go, and residents' posts stay" do
    theirs = post(@invented, "Hei fra en som ikke finnes")
    note = post(@resident, Brgen::BergenDemoSeeder::LIVE_NOTES.first[:body])
    prose = Brgen::PlausibleContent::Prose
    composed = post(@resident, "#{prose::NORWEGIAN_POST_OPENERS.first} #{prose::NORWEGIAN_POST_CLOSERS.last}")
    real = post(@resident, "Noen som har sett røyk ved Puddefjorden i dag?")
    comment = Comment.create!(user: @invented, commentable: real, content: "Enig!")
    Vote.create!(user: @invented, votable: real, value: 1)

    found = Brgen::SyntheticContent.new.remove!

    assert_equal({ accounts: 1, posts: 3, comments: 1, votes: 1 }, found)
    [ theirs, note, composed, comment ].each { |record| assert record.reload.removed_at }
    assert_nil real.reload.removed_at
    assert_equal 0, real.score
    assert @invented.reload.deletion_pending?
    refute @resident.reload.deletion_pending?
    assert_equal({ accounts: 0, posts: 0, comments: 0, votes: 0 }, Brgen::SyntheticContent.new.counts)
  end

  test "a stamped account is synthetic whatever its name" do
    newcomer = person("kari_ny@example.no", "kari_ny_i_byen")
    newcomer.update_column(:seed_origin, "city_seed")
    theirs = post(newcomer, "Jeg flyttet nettopp til Bergen")

    found = Brgen::SyntheticContent.new.remove!

    # The invented resident from setup is counted beside the stamped one.
    assert_equal 2, found[:accounts]
    assert theirs.reload.removed_at
    refute @resident.reload.deletion_pending?
  end

  test "a visitor without an account sees residents' posts" do
    real = post(@resident, "Er det åpent på Nordnes sjøbad?")
    post(@invented, "Invented")

    assert_includes Brgen::HomeFeed.scope(user: nil).map(&:id), real.id
  end

  private

  def person(email, username)
    User.create!(email_address: email, username:, password: "password123", password_confirmation: "password123", city: @city)
  end

  def post(user, content)
    Post.create!(user:, community: @community, city: @city, title: content.truncate(60), content:)
  end
end
