# frozen_string_literal: true

require "minitest/autorun"
require "date"
require "yaml"

# The unsigned-delegation admission is temporary, so it needs a date the
# repository refuses to carry it past. Without this, "temporary" is a comment.
class UnsignedDelegationReviewTest < Minitest::Test
  INVENTORY = File.expand_path("../apps.yml", __dir__)

  def test_temporary_unsigned_delegations_have_a_future_review_date
    review_by = YAML.safe_load_file(INVENTORY, permitted_classes: [ Date ])[
      "temporary_unsigned_delegations_review_by"
    ]
    refute_nil review_by, "apps.yml must date the temporary unsigned-delegation policy"

    assert_operator Date.parse(review_by.to_s), :>=, Date.today,
                    "the unsigned-delegation exemption is past #{review_by}; remove it or renew it deliberately"
  end
end
