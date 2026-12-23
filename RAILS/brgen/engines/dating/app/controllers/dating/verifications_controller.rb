# frozen_string_literal: true

# Asking to be verified, and — for whoever reviews — answering.
class Dating::VerificationsController < Dating::BaseController
  POSE_KEY = :dating_verification_pose

  before_action :require_user_session
  before_action :set_profile, only: %i[new create]
  # Each request is a photo a person has to review.
  rate_limit to: 5, within: 1.hour, only: :create, name: "verification_requests",
    with: -> { redirect_back fallback_location: root_path, alert: t("shared.flash.rate_limited") }

  # The pose is drawn here and kept in the session, never read from the form: a
  # requester who names the pose can match it to a photo they already have. A
  # reload keeps the gesture first asked for, so refreshing is not a second draw.
  def new
    session[POSE_KEY] = Dating::Verification.pose_for_request unless asked_pose
    @verification = @profile.verifications.new(pose: asked_pose)
  end

  def create
    # Posted without the page, or after the session ended: no gesture was asked for.
    return redirect_to(new_verification_path) unless asked_pose

    @verification = @profile.verifications.new(pose: asked_pose)
    @verification.selfie.attach(params.dig(:verification, :selfie)) if params.dig(:verification, :selfie)
    if @verification.save
      session.delete(POSE_KEY)
      redirect_to profile_path, notice: t("flash.dating.verification_sent")
    else
      render :new, status: :unprocessable_entity
    end
  end

  # The review queue. Reviewed by a person on purpose: face matching fails on
  # exactly the people it should not, and a wrong "not verified" on a dating
  # profile is worse than a slow one.
  def index
    return head :forbidden unless reviewer?

    @verifications = Dating::Verification.pending.includes(profile: :user).order(:created_at)
  end

  def update
    return head :forbidden unless reviewer?

    verification = Dating::Verification.pending.find(params[:id])
    case params[:decision]
    when "approve" then verification.approve!(by: Current.user, note: params[:note])
    when "reject" then verification.reject!(by: Current.user, note: params[:note])
    else return redirect_to(verifications_path, alert: t("flash.dating.verification_no_decision"))
    end
    redirect_to verifications_path, notice: t("flash.dating.verification_reviewed")
  end

  private

  def asked_pose = session[POSE_KEY].presence_in(Dating::Verification::POSES)

  def set_profile
    @profile = current_dating_profile
    redirect_to new_profile_path, alert: t("flash.dating.profile_first") if @profile.blank?
  end

  # The same admin the moderation queue uses. A dating verification is a
  # moderation decision, and inventing a second class of reviewer for it would
  # be a second place to get wrong who may see other people's selfies.
  def reviewer? = Current.user.present? && Current.user.email_address == ENV["BRGEN_ADMIN_EMAIL"]
end
