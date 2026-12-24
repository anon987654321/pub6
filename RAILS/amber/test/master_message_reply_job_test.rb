# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class MasterMessageReplyJobTest < ActiveSupport::TestCase
  FakeMessenger = Struct.new(:reply_text) do
    def reply(messages:, sender:, message:, session_key:, channel:)
      raise "missing transcript" if messages.empty?
      raise "wrong channel" unless channel == "amber-messenger"
      raise "wrong session" unless session_key.start_with?("amber:")

      reply_text
    end
  end

  test "writes MASTER's reply as a normal message without recursively enqueueing" do
    user = User.strict_loading(false).create!(
      email_address: "master-job-user@example.test", password: "password"
    )
    master = User.master_bot
    incoming = master # reserved bot recipient
    message = user.sent_messages.create!(recipient: incoming, body: "Which jacket works?")

    fake = FakeMessenger.new("The navy one.")
    Shared::MasterMessenger.stub(:new, fake) do
      assert_difference -> { Message.count }, 1 do
        MasterMessageReplyJob.new.perform(message.id)
      end
    end

    reply = Message.order(:created_at).last
    assert_equal master.id, reply.sender_id
    assert_equal user.id, reply.recipient_id
    assert_equal "The navy one.", reply.body
  end

  test "preserves the complete generated reply while retaining the user input limit" do
    user = User.strict_loading(false).create!(
      email_address: "master-long-job-user@example.test", password: "password"
    )
    master = User.master_bot
    message = user.sent_messages.create!(recipient: master, body: "Please explain.")
    answer = "blå " * 800 + "Final sentence."
    Shared::MasterMessenger.stub(:new, FakeMessenger.new(answer)) do
      MasterMessageReplyJob.new.perform(message.id)
    end
    assert_equal answer, master.sent_messages.where(recipient: user).order(:id).last.body
    refute user.sent_messages.build(recipient: master, body: answer).valid?
  end

  test "delayed reply sees only conversation through its triggering message" do
    user = User.strict_loading(false).create!(email_address: "master-delayed@example.test", password: "password")
    master = User.master_bot
    message = user.sent_messages.create!(recipient: master, body: "First")
    later = user.sent_messages.create!(recipient: master, body: "Later")
    seen = []
    fake = Object.new
    fake.define_singleton_method(:reply) { |messages:, **| seen.concat(messages.map(&:id)); "Answer" }
    Shared::MasterMessenger.stub(:new, fake) { MasterMessageReplyJob.new.perform(message.id) }
    assert_includes seen, message.id
    refute_includes seen, later.id
  end

  test "wardrobe context requires an explicit style request and belongs to the sender" do
    owner = User.strict_loading(false).create!(email_address: "stylist-owner@example.test", password: "password")
    other = User.strict_loading(false).create!(email_address: "stylist-other@example.test", password: "password")
    owner.items.create!(title: "Owned blue coat", category: "Outerwear")
    other.items.create!(title: "Unrelated private dress", category: "Dresses")
    master = User.master_bot
    captured = []
    fake = Object.new
    fake.define_singleton_method(:reply) { |**options| captured << options[:context]; "Answer" }

    Shared::MasterMessenger.stub(:new, fake) do
      ordinary = owner.sent_messages.create!(recipient: master, body: "Hello")
      MasterMessageReplyJob.new.perform(ordinary.id)
      style = owner.sent_messages.create!(recipient: master, body: "/style What should I wear?")
      MasterMessageReplyJob.new.perform(style.id)
    end

    assert_nil captured.first
    assert_includes captured.last, "Owned blue coat"
    refute_includes captured.last, "Unrelated private dress"
  end

  test "MASTER may recommend only admitted wardrobe IDs" do
    owner = User.strict_loading(false).create!(email_address: "stylist-selection@example.test", password: "password")
    other = User.strict_loading(false).create!(email_address: "stylist-other-selection@example.test", password: "password")
    coat = owner.items.create!(title: "Blue coat", category: "Outerwear")
    dress = other.items.create!(title: "Private dress", category: "Dresses")
    master = User.master_bot

    fake = Object.new
    fake.define_singleton_method(:reply) { |**| "Wear the coat.\nAMBER_ITEMS: #{coat.id}" }
    Shared::MasterMessenger.stub(:new, fake) do
      message = owner.sent_messages.create!(recipient: master, body: "/style What should I wear?")
      assert_difference -> { owner.recommendations.count }, 1 do
        MasterMessageReplyJob.new.perform(message.id)
      end
    end
    recommendation = Amber::HomeLooks.stylist_recommendation(owner)
    assert_equal [ coat.id ], recommendation.metadata.fetch("item_ids")
    assert_equal [ "Blue coat" ], Amber::HomeLooks.stylist_garments(owner, recommendation).map(&:title)
    assert_empty Amber::HomeLooks.stylist_garments(other, recommendation)
    assert_equal "Wear the coat.", master.sent_messages.where(recipient: owner).order(:id).last.body

    fake.define_singleton_method(:reply) { |**| "Try this.\nAMBER_ITEMS: #{dress.id}" }
    Shared::MasterMessenger.stub(:new, fake) do
      message = owner.sent_messages.create!(recipient: master, body: "/style Another option?")
      assert_nil Amber::HomeLooks.stylist_recommendation(owner)
      assert_no_difference -> { owner.recommendations.count } do
        MasterMessageReplyJob.new.perform(message.id)
      end
    end
  end

  test "does nothing for messages that are not addressed to MASTER" do
    user = User.strict_loading(false).create!(
      email_address: "ordinary-job-user@example.test", password: "password"
    )
    other = User.strict_loading(false).create!(
      email_address: "ordinary-job-other@example.test", password: "password"
    )
    message = user.sent_messages.create!(recipient: other, body: "hello")

    assert_no_difference -> { Message.count } do
      MasterMessageReplyJob.new.perform(message.id)
    end
  end
end
