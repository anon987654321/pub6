# frozen_string_literal: true

class Dating::MatchesController < Dating::BaseController
  before_action :require_user_session

  def index
    @pagy, @matches = pagy(
      Dating::Match.active.visible_to(Current.user)
        .includes(
          initiator: { dating_profile: { photos_attachments: :blob } },
          receiver: { dating_profile: { photos_attachments: :blob } }
        )
        .order(created_at: :desc, id: :desc)
    )
  end

  # Same visibility rule as the list, so an unmatched or blocked match is not
  # found by id alone.
  def destroy
    @match = Dating::Match.active.visible_to(Current.user).find(params[:id])
    @match.unmatch!

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to matches_path }
    end
  end
end
