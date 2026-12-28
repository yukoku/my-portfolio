class BoardsController < ApplicationController
  before_action :project_member

  def show
    @statuses = @project.ticket_metadata.find_by!(kind: "status").options
    # app/assets/javascripts/board.js の並べ替えと順序をそろえる
    @tickets_by_status = @project.tickets.with_metadata.includes(:assignee).order(:due_on, :id)
                                 .group_by(&:status_option)
  end

private

  def project_member
    @project = Project.find(params[:project_id])
    redirect_to(root_url) unless @project.accessible_by?(current_user)
  end
end
