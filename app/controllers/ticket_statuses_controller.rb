# カンバンボードから、チケットのステータスだけを変更する（JSON 専用）
class TicketStatusesController < ApplicationController
  MAX_ATTEMPTS = 3

  before_action :project_member

  def update
    attempts ||= 1
    ticket = @project.tickets.find(params[:ticket_id])
    option = @project.ticket_metadata.find_by!(kind: "status").options.find_by(id: params[:option_id])

    if option.nil?
      render_error(I18n.t("board.flash.status_not_found"))
    elsif ticket.update(status_option: option)
      render json: { message: I18n.t("board.flash.moved", ticket: ticket.title, status: option.name) }
    else
      render_error(ticket.errors.full_messages.join(" "))
    end
  rescue ActiveRecord::StaleObjectError
    # 変えるのはステータスだけなので、同時に保存された他の変更を読み直してからやり直せばよい
    retry if (attempts += 1) <= MAX_ATTEMPTS
    render_error(I18n.t("board.flash.failed"), :conflict)
  end

private

  def project_member
    @project = Project.find(params[:project_id])
    render_error(I18n.t("board.flash.forbidden"), :forbidden) unless @project.accessible_by?(current_user)
  end

  def render_error(message, status = :unprocessable_entity)
    render json: { error: message }, status: status
  end
end
