# frozen_string_literal: true

class CommentsController < ApplicationController
  before_action :require_authentication
  before_action :set_port

  def create
    comment_input = params[:comment]
    return head(:unprocessable_entity) unless comment_input.is_a?(ActionController::Parameters)

    parent_id = comment_input[:parent_id]
    parent = parent_id.blank? ? nil : @port.comments.find_by(id: positive_id(parent_id))
    return head(:unprocessable_entity) if parent_id.present? && parent.nil?

    @comment = @port.comments.build(comment_params.merge(user: Current.user, parent: parent))
    if @comment.save
      Shared::DomainEvent.record!(actor: Current.user, action: "comment.created", subject: @comment, source_vertical: "bsdports")
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to @port }
      end
    else
      render_invalid_comment
    end
  end

  def destroy
    @comment = @port.comments.find(params[:id])
    removed = nil
    if Current.user && @comment.user_id == Current.user.id
      # Recorded before the row goes: the activity row is keyed on this comment.
      @comment.record_activity!("PortCommentRemoved", source_vertical: "bsdports")
      removed = ActionView::RecordIdentifier.dom_id(@comment)
      @comment.destroy!
    end
    respond_to do |format|
      # comments/ carries no destroy template; the removal stream is built here.
      format.turbo_stream do
        removed ? render(turbo_stream: turbo_stream.remove(removed)) : head(:forbidden)
      end
      format.html { redirect_to @port }
    end
  end

  private

  # The form on the port page shows its own errors; only a no-JS post needs
  # the separate comments/new page.
  def render_invalid_comment
    respond_to do |format|
      format.turbo_stream do
        locals = { port: @port, comment: @comment }
        form = turbo_stream.replace("port_comment_form", partial: "comments/form", locals:)
        render turbo_stream: form, status: :unprocessable_entity
      end
      format.html { render :new, status: :unprocessable_entity }
    end
  end

  # A reply parent is a positive comment id in either an integer or a string
  # slot; every other shape is a malformed request, not a missing record.
  def positive_id(value) = value.to_s[/\A[1-9]\d*\z/]&.to_i

  def set_port = @port = Port.from_param(params[:port_id])
  def comment_params = params.require(:comment).permit(:content)
end
