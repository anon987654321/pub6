# frozen_string_literal: true

module Partner
  class MembershipsController < ApplicationController
    before_action :require_authentication

    def create
      program = Partner::Program.publicly_visible.find(params[:program_id])
      unless program.open?
        redirect_to partner_program_path(program), alert: t("flash.program_not_open") and return
      end

      membership = Partner::Membership.find_or_initialize_by(program: program, user: Current.user)
      if membership.persisted?
        redirect_to partner_program_path(program), notice: t("flash.already_joined_program") and return
      end

      membership.status = program.auto_approve_partners? ? "approved" : "pending"
      membership.approved_at = Time.current if membership.status == "approved"
      membership.save!
      redirect_to partner_program_path(program), notice: t("flash.application_submitted")
    end

    # The shop owner answers an application. A program that does not approve on
    # its own had no way to say yes, so everyone who joined one stayed pending.
    def update
      membership = Partner::Membership.where(status: "pending").find(params[:id])
      program = Partner::Program.includes(:store).find(membership.program_id)
      return head :forbidden unless program.store.owner_id == Current.user.id

      case params[:decision]
      when "approve" then membership.approve!
      when "reject" then membership.reject!
      else return redirect_to(partner_program_path(program), alert: t("partner.no_decision"))
      end
      redirect_to partner_program_path(program), notice: t("partner.answered")
    end

    def show
      @membership = Partner::Membership.includes(program: :store).find(params[:id])
      unless @membership.user_id == Current.user.id || @membership.program.store.owner_id == Current.user.id
        redirect_to partner_programs_path, alert: t("shared.flash.not_authorized") and return
      end

      @clicks = @membership.clicks.order(occurred_at: :desc).limit(50)
      @conversions = @membership.conversions.order(created_at: :desc).limit(50)
    end
  end
end
