require 'rails_helper'

RSpec.describe "TicketSearches", type: :request do
  let(:user) { FactoryBot.create(:user) }
  let(:other_user) { FactoryBot.create(:user) }
  let(:project) { user.projects.first }
  let!(:ticket) { FactoryBot.create(:ticket, project: project, assignee: user, creator: user, title: "サインインに失敗する") }

  before do
    [user, other_user].each(&:confirm)
    FactoryBot.create(:ticket, project: project, assignee: user, creator: user, title: "請求書を出力したい")
    Ticket.embed_outdated
  end

  def result_titles
    Nokogiri::HTML(response.body).css("#ticket-search-results li strong a").map(&:text)
  end

  it "finds a ticket whose words differ from the query" do
    sign_in user
    get ticket_search_path, params: { q: "ログインできない" }
    expect(response).to have_http_status(:ok)
    expect(result_titles).to eq([ticket.title])
  end

  it "shows only the form without a query" do
    sign_in user
    ["", "  ", nil].each do |query|
      get ticket_search_path, params: { q: query }
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("ticket-search-results")
    end
  end

  it "tells when nothing is similar" do
    sign_in user
    get ticket_search_path, params: { q: "写真" }
    expect(response.body).to include(I18n.t("ticket_search.empty"))
  end

  it "does not show tickets of projects the user has not joined" do
    sign_in other_user
    get ticket_search_path, params: { q: "ログイン" }
    expect(result_titles).to be_empty

    FactoryBot.create(:project_member, :not_accepted_invitation, user: other_user, project: project, owner: false)
    get ticket_search_path, params: { q: "ログイン" }
    expect(result_titles).to be_empty
  end

  it "can be limited to a project" do
    joined = FactoryBot.create(:project_member, user: user, owner: false).project
    in_joined = FactoryBot.create(:ticket, project: joined, assignee: user, creator: user, title: "ログインできない")
    Ticket.embed_outdated
    sign_in user
    get ticket_search_path, params: { q: "ログイン" }
    expect(result_titles).to eq([ticket.title, in_joined.title])
    get ticket_search_path, params: { q: "ログイン", project_id: joined.id }
    expect(result_titles).to eq([in_joined.title])
  end

  it "ignores a project the user cannot open" do
    sign_in other_user
    get ticket_search_path, params: { q: "ログイン", project_id: project.id }
    expect(result_titles).to be_empty
  end

  it "covers all projects for admins" do
    admin = FactoryBot.create(:user, :admin_user)
    admin.confirm
    sign_in admin
    get ticket_search_path, params: { q: "ログイン" }
    expect(result_titles).to eq([ticket.title])
  end

  it "shows a message when the model is not available" do
    allow(TextEmbedder.instance).to receive(:embed).and_raise(TextEmbedder::Unavailable)
    sign_in user
    get ticket_search_path, params: { q: "ログイン" }
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).to include(I18n.t("ticket_search.unavailable"))
    expect(response.body).not_to include(I18n.t("ticket_search.empty"))
  end

  it "requires sign in" do
    get ticket_search_path, params: { q: "ログイン" }
    expect(response).to redirect_to(new_user_session_path)
  end

  describe "similar tickets on the ticket page" do
    it "links to the similar tickets" do
      similar = FactoryBot.create(:ticket, project: project, assignee: user, creator: user, title: "ログインできない")
      Ticket.embed_outdated
      sign_in user
      get project_ticket_path(project, ticket)
      links = Nokogiri::HTML(response.body).css(".similar-tickets a").pluck("href")
      expect(links).to eq([project_ticket_path(project, similar)])
    end

    it "is hidden when there are none" do
      sign_in user
      get project_ticket_path(project, ticket)
      expect(response.body).not_to include(I18n.t("ticket.similar.title"))
    end
  end
end
