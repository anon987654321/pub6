# frozen_string_literal: true

class VisitsController < ApplicationController
  def show
    @page = Page.find(params[:id])
    @page.increment!(:views_count)
  end

  def index
    Tracking.create!(path: request.path, user: Current.user)
    @items = Item.all
  end
end
