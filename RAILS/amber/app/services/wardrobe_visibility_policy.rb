# frozen_string_literal: true

class WardrobeVisibilityPolicy
  def initialize(viewer:, owner:)
    @viewer = viewer
    @owner = owner
  end

  def can_view_wardrobe?
    return false unless @owner
    return true if @viewer == @owner

    setting = @owner.privacy_setting
    return false unless setting
    return false if @viewer && Connection.blocked_ids(@viewer).include?(@owner.id)
    return true if setting.wardrobe_public?
    return @viewer&.following?(@owner) if setting.wardrobe_followers?

    false
  end

  def can_remix_creator_wardrobe?
    return false unless @owner

    @owner.creator_profile&.public? && @owner.privacy_setting&.allow_creator_remix?
  end

  def can_run_ai_analysis?
    @viewer == @owner && @owner.present? &&
      PrivacySetting.where(user_id: @owner.id, allow_ai_analysis: true).exists?
  end
end
