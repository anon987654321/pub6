# frozen_string_literal: true

class ActivityEventsController < ApplicationController
  allow_unauthenticated_access only: :index

  # An actor with a public account: not a guest, not deleted, not on the way out.
  PRESENT_ACTOR = { guest: false, deleted_at: nil, deletion_scheduled_at: nil }.freeze

  def index
    @events = ActivityEvent.visible.public_only.readable_by(Current.user)
                           .joins(:actor).where(users: PRESENT_ACTOR).recent.limit(100)
    @events = @events.where(source_vertical: params[:vertical]) if params[:vertical].present?
    @events = @events.where(locality: params[:locality]) if params[:locality].present?
  end
end
