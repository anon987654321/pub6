# frozen_string_literal: true

class VisitsController < ApplicationController
  # A navigation GET may append an analytics event; the class ends in Event.
  def show
    @page = Page.find(params[:id])
    LinktreeEvent.create!(linktree_page: @page)
    @video.view_events.create!(user: Current.user)
  end

  # A navigation GET may stamp a read receipt on unread messages.
  def index
    Current.user.received_messages.unread.update_all(read_at: Time.current)
    @items = Item.in_current_city
  end

  def create
    Tracking.create!(path: request.path, user: Current.user)
    redirect_to root_path
  end

  def update
    @page = Page.find(params[:id])
    @page.update!(page_params)
    redirect_to @page
  end
end
