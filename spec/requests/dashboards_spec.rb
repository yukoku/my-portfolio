require 'rails_helper'

RSpec.describe "Dashboards", type: :request do
  let(:user) { FactoryBot.create(:user) }

  before { user.confirm }

  it "redirects a guest to the sign in page" do
    get dashboard_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "shows due tickets and project progress" do
    sign_in user
    get dashboard_path

    expect(response).to have_http_status(200)
    ticket = user.assigned_tickets.first
    expect(response.body).to include(project_ticket_path(ticket.project, ticket))
    expect(response.body).to include("project-progress-#{ticket.project_id}")
    expect(response.body).to include(I18n.t("dashboard.overdue.empty"))
  end

  it "limits the list and shows how many tickets are left" do
    project = user.accepted_projects.first
    FactoryBot.create_list(:ticket, Dashboard::TICKET_LIMIT + 1, project: project, assignee: user, creator: user)
    sign_in user
    get dashboard_path

    expect(response.body.scan("dashboard-ticket-main").size).to eq Dashboard::TICKET_LIMIT
    expect(response.body).to include(I18n.t("dashboard.more", count: 2))
  end

  it "shows a message when the user has no project" do
    user.project_members.destroy_all
    sign_in user
    get dashboard_path

    expect(response.body).to include(I18n.t("dashboard.progress.empty"))
  end

  describe "after sign in" do
    let(:credentials) { { user: { email: user.email, password: "password" } } }

    it "goes to the dashboard" do
      post user_session_path, params: credentials
      expect(response).to redirect_to(dashboard_path)
    end

    it "goes back to the page that required sign in" do
      get projects_path
      post user_session_path, params: credentials
      expect(response).to redirect_to(projects_path)
    end
  end
end
