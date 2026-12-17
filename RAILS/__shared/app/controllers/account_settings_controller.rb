# frozen_string_literal: true

# AN212: GDPR account deletion + export

class AccountSettingsController < ::ApplicationController
  include Shared::AccountDeletion
  include Shared::AccountSecurityActions

  # Keeping an account is done by link: a departing account cannot sign in.
  allow_unauthenticated_access only: %i[keep cancel_deletion deletion]
  before_action :require_user_session, except: %i[keep cancel_deletion deletion]
  before_action :set_departing_user, only: %i[keep cancel_deletion]

  def show
    @user = Current.user
    @sessions = @user.sessions.order(created_at: :desc)
  end

  def export
    csv = Shared::AccountExporter.new(Current.user).to_csv
    send_data csv, filename: "account-export-#{Current.user.id}.csv", type: "text/csv"
  end

  # Public entry point; deletion itself still requires an authenticated session and DELETE.
  def deletion
  end

  def destroy
    schedule_account_deletion(Current.user)
    complete_logout_for(Current.user)
    redirect_to root_path, notice: t("shared.flash.account_deletion_scheduled")
  end

  def keep
  end

  def cancel_deletion
    cancel_account_deletion(@user)
    redirect_to new_session_path, notice: t("shared.flash.account_deletion_cancelled")
  end

  private

  def set_departing_user
    @user = User.find_departing(params[:token])
    redirect_to new_session_path, alert: t("shared.flash.keep_link_invalid") unless @user
  end
end
