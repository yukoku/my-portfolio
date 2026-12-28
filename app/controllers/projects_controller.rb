class ProjectsController < ApplicationController
  before_action :authenticate_project_member, only: %i[show]
  before_action :authenticate_project_owner, only: %i[edit update destroy]

  def index
    base = if current_user.admin?
             Project.all
           else
             current_user.accepted_projects
           end
    @projects = base.includes(:tickets, :project_members).order(:due_on).page(params[:page]).per(Constants::PER)
    # MEMO:
    # ↓Mysqlのバージョンが古くてエラーになる
    # @tickets_count = Ticket.where(project: @projects).group(:project_id).count
    @tickets_count = @projects.to_h do |p|
      [p.id, p.tickets.size]
    end
    @project_members = ProjectMember.where(user: current_user, project: base).to_h do |pm|
      [pm.project_id, pm]
    end
  end

  def show
    @can_manage_project = @project.manageable_by?(current_user)
    @search = @project.tickets.with_metadata.includes(:assignee).order(:due_on).ransack(params[:q])
    @tickets = @search.result.page(params[:page]).per(Constants::PER)
    @filter_metadata = @project.ticket_metadata.where.not(kind: nil).includes(:options).order(:id)
  end

  def new
    @project = Project.new
  end

  def create
    @project = Project.new(project_params)
    if @project.save
      # プロジェクトオーナーは自動的にプロジェクトユーザーに追加する
      current_user.project_members.create!(project_id: @project.id,
                                        accepted_project_invitation: true, owner: true)
      flash[:info] = I18n.t("#{Constants::PROJECT_CRUD_FLASH}.created")
      redirect_to projects_path
    else
      render 'new'
    end
  end

  def edit; end

  def update
    if (@project.update(project_params))
      flash[:success] = I18n.t("#{Constants::PROJECT_CRUD_FLASH}.updated")
      redirect_to @project
    else
      render 'edit'
    end
  end

  def destroy
    @project.destroy
    flash[:success] = I18n.t("#{Constants::PROJECT_CRUD_FLASH}.deleted")
    redirect_to projects_path
  end

private

  def project_params
    params.require(:project).permit(:name, :description, :due_on)
  end

  def authenticate_project_member
    @project = Project.find(params[:id])
    redirect_to projects_path unless @project.accessible_by?(current_user)
  end

  def authenticate_project_owner
    @project = Project.find(params[:id])
    redirect_to projects_path unless @project.manageable_by?(current_user)
  end
end
