# frozen_string_literal: true

class OperatorController < ApplicationController
  before_action :require_real_user

  def index
    today = Time.current
    @today_shifts = Shift.where(starts_at: today.beginning_of_day..today.end_of_day).order(:starts_at)
    @open_requests = FoodRequest.where(status: "pending").order(created_at: :desc).limit(10)
    @reuse_counts = FoodItem.group(:category).count
    @route = DeliveryRoute.find_by(route_date: Date.current) || RoutePlanner.build_for
    @notification_failures = SolidQueue::FailedExecution.order(created_at: :desc).limit(5) if defined?(SolidQueue::FailedExecution)
    @next_action = next_recommended_action
  end

  private

  def next_recommended_action
    return "Assign an open shift" if Shift.where(state: :open).future.exists?
    return "Review pending food requests" if @open_requests.any?
    return "Pack urgent reuse items" if FoodItem.urgent.available.exists?

    "All clear – review today's route"
  end
end
