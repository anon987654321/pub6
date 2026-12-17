# frozen_string_literal: true

# Community sub-resources use the route ID; wiki resolves slugs separately.
module CommunityScoped
  extend ActiveSupport::Concern

  private

  def set_community
    @community = Community.find(params[:community_id])
  end
end
