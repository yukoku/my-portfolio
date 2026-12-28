class TicketSearchesController < ApplicationController
  def show
    @ticket_search = TicketSearch.new(current_user, params[:q], project_id: params[:project_id])
    @ticket_search.tickets
  rescue TextEmbedder::Unavailable => e
    logger.error(e.message)
    flash.now[:danger] = I18n.t("ticket_search.unavailable")
    render status: :service_unavailable
  end
end
