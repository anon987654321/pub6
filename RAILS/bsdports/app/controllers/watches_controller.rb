# frozen_string_literal: true

# The ports a reader watches, the newest version change first. Watch saved a
# row that no page ever showed again.
class WatchesController < ApplicationController
  before_action :require_authentication

  def index
    watched = Port.where(id: Watch.where(user_id: Current.user.id).select(:port_id)).includes(:category)
    @pagy, @ports = pagy(watched.order(Arel.sql("last_updated IS NULL, last_updated DESC"), :name))
  end
end
