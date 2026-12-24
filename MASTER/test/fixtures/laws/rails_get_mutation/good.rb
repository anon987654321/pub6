# frozen_string_literal: true

class VisitsController < ApplicationController
  def show
    @page = Page.find(params[:id])
  end

  def index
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
