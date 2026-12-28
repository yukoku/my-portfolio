require 'rails_helper'

RSpec.describe "Boards", type: :request do
  let(:user) { FactoryBot.create(:user) }
  let(:other_user) { FactoryBot.create(:user) }
  let(:project) { user.projects.first }
  let(:ticket) { project.tickets.first }
  let(:statuses) { project.ticket_metadata.find_by!(kind: "status").options }

  before { [user, other_user].each(&:confirm) }

  def move(ticket, option_id, in_project: project)
    patch project_ticket_status_path(in_project, ticket), params: { option_id: option_id }, as: :json
  end

  def done
    statuses.find_by!(closed: true)
  end

  def current_status(ticket)
    Ticket.find(ticket.id).status_option
  end

  describe "GET /projects/:project_id/board" do
    it "shows every status in order, including ones added by the owner" do
      statuses.create!(name: "レビュー中")
      sign_in user
      get project_board_path(project)
      expect(response).to have_http_status(:ok)
      names = Nokogiri::HTML(response.body).css("[data-board-column] h2 span:first-child").map(&:text)
      expect(names).to eq(%w[未着手 着手中 完了 レビュー中])
    end

    it "shows all tickets of the project in the column of their status" do
      tickets = FactoryBot.create_list(:ticket, Constants::PER + 1, project: project, assignee: user)
      tickets.each { |t| t.update!(status_option: done) }
      sign_in user
      get project_board_path(project)
      cards = Nokogiri::HTML(response.body).css("[data-option-id='#{done.id}'] [data-board-card]")
      expect(cards.map { |card| card["data-ticket-id"].to_i }).to eq(tickets.map(&:id))
    end

    it "redirects users who are not accepted members" do
      FactoryBot.create(:project_member, :not_accepted_invitation, user: other_user, project: project, owner: false)
      sign_in other_user
      get project_board_path(project)
      expect(response).to redirect_to(root_url)
    end

    it "requires sign in" do
      get project_board_path(project)
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "PATCH /projects/:project_id/tickets/:ticket_id/status" do
    it "changes the status, even for an overdue ticket" do
      ticket.update_columns(due_on: 3.days.ago)
      sign_in user
      move(ticket, done.id)
      expect(response).to have_http_status(:ok)
      expect(current_status(ticket)).to eq(done)
    end

    it "records the move in the ticket history" do
      sign_in user
      from = current_status(ticket).name
      expect { move(ticket, done.id) }.to change { ticket.ticket_histories.count }.by(1)
      history = ticket.ticket_histories.order(:id).last
      expect(history.user).to eq(user)
      expect(history.changes_list.map { |change| [change.before, change.after] }).to eq([[from, done.name]])
    end

    it "keeps a change that was saved at the same time" do
      raced = false
      allow_any_instance_of(Ticket).to receive(:update).and_wrap_original do |original, *args|
        ticket.class.where(id: ticket.id).update_all("title = 'changed', lock_version = lock_version + 1") unless raced
        raced = true
        original.call(*args)
      end
      sign_in user
      move(ticket, done.id)
      expect(response).to have_http_status(:ok)
      expect(current_status(ticket)).to eq(done)
      expect(ticket.reload.title).to eq("changed")
    end

    it "responds with an error when the conflict continues" do
      allow_any_instance_of(Ticket).to receive(:update).and_raise(ActiveRecord::StaleObjectError)
      sign_in user
      move(ticket, done.id)
      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body["error"]).to eq(I18n.t("board.flash.failed"))
    end

    it "is allowed for members who are not the owner" do
      FactoryBot.create(:project_member, user: other_user, project: project, owner: false)
      sign_in other_user
      move(ticket, done.id)
      expect(current_status(ticket)).to eq(done)
    end

    it "is forbidden for users who are not accepted members" do
      FactoryBot.create(:project_member, :not_accepted_invitation, user: other_user, project: project, owner: false)
      sign_in other_user
      expect { move(ticket, done.id) }.not_to(change { current_status(ticket) })
      expect(response).to have_http_status(:forbidden)
    end

    it "does not reach a ticket of another project" do
      sign_in user
      other_ticket = other_user.projects.first.tickets.first
      expect { move(other_ticket, done.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "rejects options that are not a status of the project" do
      sign_in user
      other_status = other_user.projects.first.ticket_metadata.find_by!(kind: "status").options.last
      priority = project.ticket_metadata.find_by!(kind: "priority").options.first
      [other_status.id, priority.id, 0, nil].each do |id|
        expect { move(ticket, id) }.not_to(change { current_status(ticket) })
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end
end
