# frozen_string_literal: true

module Fediverse
  # Handles a verified inbox activity.
  #
  # Everything reaching here has already had its signature checked, so the
  # sender is who they claim. What is still not true is that the sender is
  # allowed to act on the object — a verified actor can still send a Delete for
  # somebody else's post, and each handler checks that separately.
  class InboxProcessor
    HANDLED = %w[Follow Undo Accept Reject Create Announce Like Delete].freeze

    def initialize(activity, actor)
      @activity = activity
      @actor = actor
    end

    def call
      type = @activity["type"].to_s
      return :ignored unless HANDLED.include?(type)

      uri = @activity["id"].to_s
      return :ignored if uri.blank?

      # Claim through the unique index before executing any handler. Roll back
      # the claim and primary database effects together on failure. The queue
      # database is separate; this does not prove exactly-once remote delivery.
      FediActivity.transaction(requires_new: true) do
        claim = FediActivity.insert_all(
          [ { uri: uri, activity_type: type, fedi_actor_id: @actor.id, received_at: Time.current } ],
          unique_by: :index_fedi_activities_on_uri, returning: %w[id]
        )
        next :duplicate if claim.rows.empty?

        send(:"handle_#{type.downcase}")
      end
    end

    private

    def handle_follow
      target = local_user(@activity["object"])
      return :unknown_target unless target

      follow = FediFollow.find_or_initialize_by(fedi_actor: @actor, user: target, direction: "inbound")
      follow.activity_uri = @activity["id"]
      follow.state = "accepted"
      follow.save!

      # Accept immediately: brgen accounts are public, so there is nothing to
      # approve, and a Follow left pending is one the remote side shows as
      # succeeded while we never deliver anything.
      Fediverse::DeliveryJob.perform_later(
        inbox_url: @actor.inbox_url,
        user_id: target.id,
        payload: Serializer.accept(
          follow_activity_uri: @activity["id"],
          actor_uri: @actor.uri,
          local_actor_uri: target.actor_uri
        ).to_json
      )
      :accepted
    end

    # The other half of a follow we sent. Until this landed, an outbound follow
    # stayed pending forever and nothing said whether the remote side had agreed.
    def handle_accept
      follow = outbound_follow_for(@activity["object"])
      return :unknown_target unless follow

      follow.accept!
      :accepted
    end

    # A refusal is a real answer, and keeping the row as pending would read as
    # "still waiting" for good.
    def handle_reject
      follow = outbound_follow_for(@activity["object"])
      return :unknown_target unless follow

      follow.destroy
      :rejected
    end

    def handle_undo
      inner = @activity["object"]
      return :ignored unless inner.is_a?(Hash) && inner["type"] == "Follow"

      target = local_user(inner["object"])
      return :unknown_target unless target

      FediFollow.inbound.find_by(fedi_actor: @actor, user: target)&.destroy
      :unfollowed
    end

    # Remote posts are not ingested in this pass — see the old backlog 2.1. The
    # activity is recorded (so a redelivery is a duplicate rather than a
    # reprocess) and dropped, which is honest: pretending to accept content we
    # do not store would leave the sender believing it arrived.
    def handle_create = :not_ingested
    def handle_announce = :not_ingested
    def handle_like = :not_ingested

    # A Delete may only remove something its sender owns. A verified signature
    # proves who is asking, not what they are allowed to ask for.
    def handle_delete
      object = @activity["object"]
      object_uri = object.is_a?(Hash) ? object["id"] : object
      return :ignored unless object_uri.is_a?(String)
      return forget_actor if object_uri == @actor.uri
      return :not_ours unless actor_owned_uri?(object_uri)

      FediActivity.where(uri: object_uri, fedi_actor_id: @actor.id)
                  .where.not(uri: @activity["id"]).destroy_all
      :deleted
    end

    # The account itself is gone. Its follows are all this app holds for it, and
    # left standing every later post was delivered to an inbox nobody has.
    def forget_actor
      FediFollow.where(fedi_actor: @actor).destroy_all
      :deleted
    end

    def actor_owned_uri?(object_uri)
      actor = URI(@actor.uri.to_s)
      object = URI(object_uri)
      return false unless actor.scheme == object.scheme
      return false unless actor.host == object.host
      return false unless actor.port == object.port

      actor_path = actor.path.delete_suffix("/")
      object.path.start_with?("#{actor_path}/")
    rescue URI::InvalidURIError
      false
    end

    # Accepts either a bare URI or an embedded object, because both are sent in
    # practice.
    # Accepts either the Follow activity's uri or the embedded object, because
    # both shapes are sent — and matches on the actor too, so one instance cannot
    # accept another's follow.
    def outbound_follow_for(object)
      uri = object.is_a?(Hash) ? object["id"] : object
      return nil if uri.blank?

      FediFollow.outbound.find_by(fedi_actor: @actor, activity_uri: uri)
    end

    def local_user(object)
      uri = object.is_a?(Hash) ? object["id"] : object
      return nil unless uri.is_a?(String)

      username = uri[%r{/users/([^/]+)\z}, 1]
      return nil if username.blank?

      host = URI(uri).host
      city = City.find_by(domain: host)
      return nil if city.blank?

      User.find_by(username: username, city_id: city.id)
    rescue URI::InvalidURIError
      nil
    end
  end
end
