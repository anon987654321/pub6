# The community sub-resources scope to the community named in the route. Wiki
# resolves slugs as well, so it keeps its own set_community.
module CommunityScoped
  extend ActiveSupport::Concern

  private

  def set_community
    @community = Community.find(params[:community_id])
  end
end
