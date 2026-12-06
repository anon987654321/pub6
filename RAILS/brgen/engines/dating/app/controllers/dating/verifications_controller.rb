# frozen_string_literal: true

# Asking to be verified, and — for whoever reviews — answering.
class Dating::VerificationsController < Dating::BaseController
  # What a reviewer may decide, and the method each decision runs.
  DECISIONS = { "approve" => :approve!, "reject" => :reject! }.freeze

  before_action :require_user_session
  before_action :set_profile, only: %i[new create]
  # Each request is a photo a person has to review.
  rate_limit to: 5, within: 1.hour, only: :create, name: "verification_requests",
    with: -> { redirect_back fallback_location: root_path, alert: t("shared.flash.rate_limited") }

  # The pose is drawn here and carried in the form, so the reviewer knows which
  # gesture was asked for. Drawing it at submit time would let a stale photo be
  # posted against whatever pose came up.
  def new
    @verification = @profile.verifications.new(pose: Dating::Verification.pose_for_request)
  end

  def create
    pose, selfie = params.require(:verification).values_at(:pose, :selfie)
    @verification = @profile.verifications.new(pose:)
    @verification.selfie.attach(selfie) if selfie
    if @verification.save
      redirect_to profile_path, notice: t("flash.dating.verification_sent")
    else
      render :new, status: :unprocessable_entity
    end
  end

  def index
    return head :forbidden unless reviewer?

    @verifications = Dating::Verification.pending.includes(profile: :user).order(:created_at)
  end

  def update
    return head :forbidden unless reviewer?

    verification = Dating::Verification.pending.find(params[:id])
    return redirect_to(verifications_path, alert: t("flash.dating.verification_no_decision")) unless DECISIONS.key?(params[:decision])

    verification.public_send(DECISIONS.fetch(params[:decision]), by: Current.user, note: params[:note])
    redirect_to verifications_path, notice: t("flash.dating.verification_reviewed")
  end

  private

  def set_profile
    @profile = current_dating_profile
    redirect_to new_profile_path, alert: t("flash.dating.profile_first") if @profile.blank?
  end

  # The same admin the moderation queue uses. A dating verification is a
  # moderation decision, and inventing a second class of reviewer for it would
  # be a second place to get wrong who may see other people's selfies.
  def reviewer?
    expected = ENV["BRGEN_ADMIN_EMAIL"].to_s.strip
    expected.present? && Current.user&.email_address == expected
  end
end
