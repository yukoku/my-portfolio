class TicketsController < ApplicationController
  before_action :project_member, except: %i[index]
  before_action :project_ticket, only: %i[edit show update destroy destroy_attached_file]

  def new
    @project = Project.find(params[:project_id])
    @ticket = Ticket.new
    @metadata = TicketMetadata.where(project_id: params[:project_id])
    @metadata.each do |m|
      @ticket.ticket_metadata_values.build(ticket_metadata_id: m.id)
    end
  end

  def edit
    @project = Project.find(params[:project_id])
    @ticket = Ticket.includes(:ticket_metadata_values).find(params[:id])
    @ticket.build_missing_metadata_values
  end

  def index
    base = if current_user.admin?
             Ticket.all
           else
             current_user.assigned_tickets.where(project: current_user.accepted_projects)
           end
    @search = base.includes(:project).order(:due_on).ransack(params[:q])
    @tickets = @search.result.page(params[:page]).per(Constants::PER)
  end

  def create
    @project = Project.find(params[:project_id])
    @ticket = Ticket.new(ticket_params.except(:lock_version))
    @ticket.creator_id = current_user.id
    @ticket.project_id = @project.id
    if @ticket.save
      notify_assignee
      flash[:info] = I18n.t("#{Constants::TICKET_CRUD_FLASH}.created")
      redirect_to project_ticket_url(@project, @ticket)
    else
      render 'new'
    end
  end

  def show
    @comment = Comment.new
    @metadata = TicketMetadata.where(project_id: params[:project_id])
    @metadata_values = TicketMetadataValue.where(ticket_id: @ticket.id).index_by do |mv|
      mv.ticket_metadata_id
    end
  end

  def update
    @project = Project.find(params[:project_id])
    @ticket_update = TicketUpdate.new(Ticket.find(params[:id]), ticket_params)
    saved = @ticket_update.save
    @ticket = @ticket_update.ticket
    if saved
      notify_assignee if @ticket.saved_change_to_assignee_id?
      flash[:success] = I18n.t("#{Constants::TICKET_CRUD_FLASH}.updated")
      redirect_to project_ticket_url(@project, @ticket)
    else
      @ticket.build_missing_metadata_values
      render 'edit', status: @ticket_update.conflict? ? :conflict : :ok
    end
  end

  def destroy
    @project = Project.find(params[:project_id])
    ticket = Ticket.find(params[:id])
    ticket.destroy
    flash[:success] = I18n.t("#{Constants::TICKET_CRUD_FLASH}.deleted")
    redirect_to @project
  end

  def destroy_attached_file
    if @ticket.attached_files.attached?
      @attached_file = @ticket.attached_files.find_by(id: params[:attached_file_id])
      @ticket.remove_attached_file(@attached_file) if @attached_file
      redirect_to project_ticket_url(@project, @ticket)
    end
  end

private

  def notify_assignee
    assignee = @ticket.assignee
    return unless @ticket.notifiable?(assignee, actor: current_user)

    TicketMailer.with(recipient: assignee, actor: current_user, ticket: @ticket).assigned_email.deliver_later
  end

  def ticket_params
    params.require(:ticket).permit(:title, :description, :due_on, :assignee_id, :lock_version,
                                   attached_files: [],
                                   ticket_metadata_values_attributes: %i[id ticket_metadata_id ticket_metadata_option_id])
  end

  def project_member
    @project = Project.find(params[:project_id])
    redirect_to(root_url) unless @project.accessible_by?(current_user)
  end

  def project_ticket
    @project = Project.find(params[:project_id])
    @ticket = Ticket.find(params[:id])
    redirect_to(root_url) unless @project&.tickets.include?(@ticket)
  end
end
