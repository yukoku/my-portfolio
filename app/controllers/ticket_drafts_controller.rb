# メモから AI がチケットの下書きを作り、本人が確認してから登録する
class TicketDraftsController < ApplicationController
  include AssigneeNotification

  REFRESH_SECONDS = 3

  before_action :project_member
  before_action :own_batch, only: %i[show update destroy]

  def new
    @batch = TicketDraftBatch.new
    @unregistered_batches = own_batches.order(id: :desc)
  end

  def create
    own_batches.expired.delete_all
    @batch = own_batches.new(params.expect(ticket_draft_batch: [:memo]))
    if @batch.save
      TicketDraftJob.perform_later(@batch)
      redirect_to project_ticket_draft_path(@project, @batch)
    else
      render 'new', status: :unprocessable_content
    end
  end

  def show
    # 下書きができるまで、ブラウザに数秒おきに読み込み直してもらう
    response.headers["Refresh"] = REFRESH_SECONDS.to_s if @batch.waiting?
    @form = TicketDraftForm.new(@batch)
  end

  def update
    @form = TicketDraftForm.new(@batch, draft_params)
    if @form.save
      @form.selected_tickets.each { |ticket| notify_assignee(ticket) }
      flash[:success] = I18n.t("ticket_draft.flash.registered", count: @form.selected_tickets.size)
      redirect_to @project
    else
      flash.now[:danger] = I18n.t("ticket_draft.flash.#{@form.selected_tickets.empty? ? 'none_selected' : 'invalid'}")
      render 'show', status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotFound
    redirect_to_new
  end

  def destroy
    @batch.destroy
    flash[:success] = I18n.t("ticket_draft.flash.discarded")
    redirect_to new_project_ticket_draft_path(@project)
  end

  private

  def draft_params
    params.permit(drafts: [:selected, *TicketDraftForm::FIELDS])[:drafts].to_h
  end

  def project_member
    @project = Project.find(params[:project_id])
    redirect_to(root_url) unless @project.accessible_by?(current_user)
  end

  # 下書きは作った本人だけが見られる
  def own_batches
    TicketDraftBatch.where(project: @project, user: current_user)
  end

  def own_batch
    @batch = own_batches.find_by(id: params[:id])
    redirect_to_new unless @batch
  end

  def redirect_to_new
    flash[:danger] = I18n.t("ticket_draft.flash.not_found")
    redirect_to new_project_ticket_draft_path(@project)
  end
end
