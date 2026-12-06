# frozen_string_literal: true

# A deterministic identicon per user id, drawn as SVG by Quilt::Identicon, so no
# native image dependency is needed. Keyed on id rather than email, so it cannot
# be reversed toward a real address; the same id renders the same pattern every
# time, so the response caches indefinitely.
#
# A person who uploaded a photo (users#edit) gets that instead. Only a public
# profile's photo is served: a departing, deleted or nonexistent id answers
# with the identicon, exactly as an id with no photo does, so the response
# still says nothing about whether an account is leaving.
class AvatarsController < ApplicationController
  def show
    identifier = params[:id].to_s
    return head :not_found unless identifier.match?(/\A\d+\z/)

    expires_in 1.year, public: true
    photo = uploaded_photo(identifier)
    return redirect_to(rails_representation_path(photo.variant(:profile))) if photo

    svg = Quilt::Identicon.new(identifier, scale: 6, transparent: true, format: "svg").to_blob
    render plain: svg, content_type: "image/svg+xml"
  end

  private

  def uploaded_photo(identifier)
    avatar = User.public_profiles.find_by(id: identifier)&.avatar
    avatar if avatar&.attached?
  end
end
