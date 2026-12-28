class TicketMetadataOptionsController < ApplicationController
  before_action :project_owner
  before_action :project_option, only: %i[update destroy move]

  def index
    @metadata = @project.ticket_metadata.includes(:options).order(:id)
  end

  def create
    metadata = @project.ticket_metadata.find(params[:ticket_metadata_id])
    option = metadata.options.new(option_params)
    redirect_with_result(option, option.save, "created")
  end

  def update
    redirect_with_result(@option, @option.update(option_params), "updated")
  end

  def destroy
    redirect_with_result(@option, @option.destroy, "deleted")
  end

  def move
    @option.move(params[:direction])
    redirect_to project_ticket_metadata_options_path(@project)
  end

  private

  def option_params
    params.require(:ticket_metadata_option).permit(:name, :closed)
  end

  def project_owner
    @project = Project.find(params[:project_id])
    redirect_to(root_url) unless @project.manageable_by?(current_user)
  end

  def project_option
    @option = TicketMetadataOption.where(ticket_metadata: @project.ticket_metadata).find(params[:id])
  end

  def redirect_with_result(option, succeeded, message)
    if succeeded
      flash[:success] = I18n.t("#{Constants::TICKET_METADATA_OPTION_CRUD_FLASH}.#{message}")
    else
      flash[:danger] = option.errors.full_messages.join(" ")
    end
    redirect_to project_ticket_metadata_options_path(@project)
  end
end
