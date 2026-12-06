# frozen_string_literal: true

require "minitest/autorun"

# The erasure contract for a closed account: which rows the purge job nulls,
# which it destroys, and which public threads stay. Read as a contract against
# the job source, so a model that gains an owner column without an erasure path
# fails here rather than in production.
class AmberErasureContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  JOB = "RAILS/amber/app/jobs/user_purge_job.rb"

  # Polymorphic rows: the model expression the job calls, the column stem it
  # filters by, and the subject types it erases.
  POLYMORPHIC_ERASURES = {
    "Comment" => ["commentable", %w[Item Outfit]],
    "Shared::ReviewCase" => ["reviewable", %w[Item Outfit]],
    "reaction_model" => ["reactable", %w[Item Message Comment]],
    "notification_model" => ["notifiable", %w[Item Message Comment]],
    "Vote" => ["votable", %w[Item Message Comment]],
    "Shared::OutboundClick" => ["subject", %w[Item Outfit Message Comment]],
  }.freeze

  # The id set each subject type is matched against.
  ID_SETS = {
    "Item" => "item_ids",
    "Outfit" => "outfit_ids",
    "Message" => "message_ids",
    "Comment" => "private_comment_ids",
  }.freeze

  ITEM_LINKED_MODELS = %w[
    CreatorWardrobeItem WardrobeItem Recommendation DeclutterReview DeclutterOutcome
  ].freeze

  ERASED_MODELS = %w[
    Profile CreatorProfile PrivacySetting ExternalIdentity IdentityVerification ConsentEvent
    AccountMerge Notification Shared::OutboundClick Reaction Vote Follow Connection Message LiveStream
    WearLog DeclutterReview DeclutterChallenge DeclutterOutcome Recommendation PackingList
    PlannedOutfit StylePreference Outfit Item WardrobeItem Session
  ].freeze

  def read(relative) = File.read(File.join(ROOT, relative))

  def job = @job ||= read(JOB)

  def test_amber_runs_a_daily_purge_after_the_deletion_grace_period
    recurring = read("RAILS/amber/config/recurring.yml")
    section = recurring.split(/^development:/).first

    assert_match(/^  purge_deleted_users:\n    class: UserPurgeJob\n    queue: bulk\n    schedule: every day at 3:50am$/m, section)
    assert_includes job, 'where("deletion_scheduled_at <= ?", Time.current)'
  end

  def test_private_identity_and_wardrobe_rows_are_explicitly_erased
    ERASED_MODELS.each do |model|
      assert_includes job, "model: \"#{model}\"", "erasure list missing #{model}"
    end
    assert_includes job, 'model: "AccountMerge", key: :guest_user_id'
    assert_includes job, 'model: "Notification", key: :actor_id'
  end

  def test_the_account_is_anonymised_rather_than_left_readable
    assert_includes job, "def anonymise(user)"
    assert_includes job, "deleted_at: Time.current"
    assert_includes job, "deletion_scheduled_at: nil"
    assert_includes job, 'email_address: "purged-'
    assert_includes job, "def nullify_review_cases(user)"
    assert_includes job, "reviewer_id: nil"
  end

  def test_every_erasure_table_is_resolved_by_name_and_fails_loudly
    assert_includes job, "def resolve!(name)"
    assert_includes job, 'raise "erasure table unavailable: #{name}"'
  end

  def test_public_threads_remain_but_private_item_and_outfit_links_are_removed
    assert_includes job, "Public posts and comments remain"
    assert_includes job, "Post.where(item_id: item_ids).update_all(item_id: nil)"
    assert_includes job, "Post.where(outfit_id: outfit_ids).update_all(outfit_id: nil)"
    ITEM_LINKED_MODELS.each { |model| assert_includes job, "#{model}.where(item_id: item_ids)" }
    assert_includes job, "destroy_each(DeclutterChallenge.where(item_id: item_ids))"
    assert_includes job, "Message.where(sender_id: user_id).or(Message.where(recipient_id: user_id))"
    refute_match(/\{ model: "Post", key: :user_id \}/, job)
    refute_match(/\{ model: "Comment", key: :user_id \}/, job)
  end

  def test_polymorphic_rows_are_erased_for_every_private_subject_type
    POLYMORPHIC_ERASURES.each do |model, (stem, subjects)|
      subjects.each do |subject|
        assert_includes job,
                        "#{model}.where(#{stem}_type: \"#{subject}\", #{stem}_id: #{ID_SETS.fetch(subject)})"
      end
    end
  end

  def test_amber_schema_changes_remain_app_owned_migrations
    migrations = Dir.glob(File.join(ROOT, "RAILS/amber/db/migrate/*.rb")).map { |path| File.basename(path) }

    assert_includes migrations, "20261021230100_add_federated_identity_tables_to_amber.rb"
    assert_includes migrations, "20261021230200_add_guest_account_merges_to_amber.rb"
    refute_includes job, "create_table"
  end
end
