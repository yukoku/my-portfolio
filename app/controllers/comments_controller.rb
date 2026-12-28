class CommentsController < ApplicationController
  before_action :project_member
  before_action :project_ticket
  before_action :ticket_comment, only: :destroy

  def create
    @comment = Comment.new(comment_params)
    @comment.user_id = current_user.id
    @comment.ticket_id = @ticket.id
    if @comment.save
      notify_ticket_participants
      flash[:success] = I18n.t("#{Constants::COMMENT_CRUD_FLASH}.created")
      redirect_to project_ticket_url(@project, @ticket)
    else
      @metadata = TicketMetadata.where(project_id: @project.id).order(:id)
      @metadata_values = TicketMetadataValue.includes(:ticket_metadata_option).where(ticket_id: @ticket.id).index_by do |mv|
        mv.ticket_metadata_id
      end
      render 'tickets/show'
    end
  end

  def destroy
    Comment.find(params[:id]).destroy
    flash[:success] = I18n.t("#{Constants::COMMENT_CRUD_FLASH}.deleted")
    redirect_to project_ticket_url(@project, @ticket)
  end

private

  def notify_ticket_participants
    [@ticket.assignee, @ticket.creator].uniq.each do |user|
      next unless @ticket.notifiable?(user, actor: current_user)

      TicketMailer.with(recipient: user, comment: @comment).commented_email.deliver_later
    end
  end

  def comment_params
    params.require(:comment).permit(:content)
  end

  def project_member
    @project = Project.find(params[:project_id])
    redirect_to(root_url) unless @project.accessible_by?(current_user)
  end

  def project_ticket
    @project = Project.find(params[:project_id])
    @ticket = Ticket.find(params[:ticket_id])
    redirect_to(root_url) unless @project&.tickets.include?(@ticket)
  end

  def ticket_comment
    @ticket = Ticket.find(params[:ticket_id])
    @comment = Comment.find(params[:id])
    redirect_to(root_url) unless @ticket&.comments.include?(@comment)
  end
end
