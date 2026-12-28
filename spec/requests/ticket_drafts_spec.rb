require 'rails_helper'

RSpec.describe "TicketDrafts", type: :request do
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create_member }
  let(:member) { create_member }
  let(:project) { FactoryBot.create(:project) }
  let(:batch) { TicketDraftBatch.last }

  before do
    user.confirm
    sign_in user
  end

  def create_member(*traits)
    user = FactoryBot.create(:user)
    FactoryBot.create(:project_member, *traits, user: user, project: project, owner: false)
    user
  end

  def post_memo(memo = "メモ")
    post project_ticket_drafts_path(project), params: { ticket_draft_batch: { memo: memo } }
  end

  def write_drafts(*tickets)
    LocalLlm.instance.respond_with(*tickets) if tickets.any?
    perform_enqueued_jobs(only: TicketDraftJob) { post_memo }
  end

  def register(drafts)
    patch project_ticket_draft_path(project, batch), params: { drafts: drafts }
  end

  def html
    Nokogiri::HTML(response.body)
  end

  describe "writing drafts" do
    it "waits by reloading the page until the job finishes" do
      post_memo
      expect(TicketDraftJob).to have_been_enqueued.with(batch)
      follow_redirect!
      expect(response.headers["Refresh"]).to be_present
      expect(response.body).to include(I18n.t("ticket_draft.waiting"))

      travel(TicketDraftBatch::TIME_LIMIT + 1.second) { get project_ticket_draft_path(project, batch) }
      expect(response.headers["Refresh"]).to be_nil
      expect(response.body).to include(I18n.t("ticket_draft.failed"))
    end

    it "shows the drafts for review without creating tickets" do
      priority = project.metadata_options("priority").first
      expect do
        write_drafts({ title: "直す", assignee: member.name, priority: priority.name, deadline_words: "明日まで",
                       due_on: Time.zone.tomorrow.iso8601 })
      end.not_to change(project.tickets, :count)
      follow_redirect!
      expect(response.headers["Refresh"]).to be_nil
      expect(html.at_css("[name='drafts[0][title]']")["value"]).to eq("直す")
      expect(html.at_css("[name='drafts[0][due_on]']")["value"]).to eq(Time.zone.tomorrow.iso8601)
      expect(html.css("option[selected]").pluck("value")).to eq([member.id.to_s, priority.id.to_s])
      expect(response.body).to include(I18n.t("ticket_draft.deadline_words", words: "明日まで"))
    end

    it "tells when there is no work in the memo" do
      write_drafts
      follow_redirect!
      expect(response.body).to include(I18n.t("ticket_draft.empty"))
    end

    it "keeps the memo when the AI is not available" do
      LocalLlm.instance.fail_with(LocalLlm::Unavailable.new("down"))
      write_drafts
      follow_redirect!
      expect(response.body).to include(I18n.t("ticket_draft.failed"))
      expect(html.at_css("textarea").text.strip).to eq("メモ")
    end

    it "rejects an empty or too long memo" do
      [" ", "あ" * (TicketDraftBatch::MAX_MEMO_LENGTH + 1)].each do |memo|
        expect { post_memo(memo) }.not_to change(TicketDraftBatch, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
      expect { post_memo("あ\r\n" * (TicketDraftBatch::MAX_MEMO_LENGTH / 2)) }.to change(TicketDraftBatch, :count).by(1)
    end

    it "deletes old drafts that were never registered" do
      post_memo
      old = batch
      travel(TicketDraftBatch::KEEP_FOR + 1.day) { post_memo }
      expect(TicketDraftBatch.exists?(old.id)).to be(false)
    end
  end

  describe "registering drafts" do
    before { write_drafts({ title: "一つ目" }, { title: "二つ目" }) }

    it "creates only the selected tickets with the corrected values and notifies the assignee" do
      priority = project.metadata_options("priority").first
      expect do
        register("0" => { selected: "1", title: "直した", description: "説明", assignee_id: member.id,
                          due_on: Time.zone.tomorrow.iso8601, priority_option_id: priority.id, attribute_option_id: "" },
                 "1" => { title: "二つ目" })
      end.to change(project.tickets, :count).by(1).and have_enqueued_mail(TicketMailer, :assigned_email).once
      expect(response).to redirect_to(project_path(project))
      ticket = project.tickets.order(:id).last
      expect(ticket).to have_attributes(title: "直した", description: "説明", assignee: member, creator: user,
                                        due_on: Time.zone.tomorrow, priority_option: priority, attribute_option: nil)
      expect(ticket.status_option).to eq(project.metadata_options("status").first)
      expect(TicketDraftBatch.count).to eq(0)
    end

    it "creates nothing when one of the selected drafts is invalid" do
      expect do
        register("0" => { selected: "1", title: "一つ目を直した" }, "1" => { selected: "1", title: "" })
      end.not_to change(Ticket, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(I18n.t("ticket_draft.flash.invalid"))
      expect(html.at_css("[name='drafts[0][title]']")["value"]).to eq("一つ目を直した")
    end

    it "asks to select a draft when none is selected" do
      [{ "0" => { title: "一つ目" } }, nil].each do |drafts|
        expect { register(drafts) }.not_to change(Ticket, :count)
        expect(response.body).to include(I18n.t("ticket_draft.flash.none_selected"))
      end
    end

    it "does not register twice" do
      url = project_ticket_draft_path(project, batch)
      2.times { patch url, params: { drafts: { "0" => { selected: "1", title: "一つ目" } } } }
      expect(response).to redirect_to(new_project_ticket_draft_path(project))
      expect(project.tickets.count).to eq(1)
    end

    it "ignores assignees and options that do not belong to the project" do
      other_option = FactoryBot.create(:project).metadata_options("priority").first
      register("0" => { selected: "1", title: "一つ目", assignee_id: create_member(:not_accepted_invitation).id,
                        priority_option_id: other_option.id })
      expect(project.tickets.last).to have_attributes(assignee: nil, priority_option: nil)
    end

    it "can be discarded" do
      expect { delete project_ticket_draft_path(project, batch) }.to change(TicketDraftBatch, :count).by(-1)
    end
  end

  describe "authorization" do
    it "hides the drafts from other members" do
      post_memo
      member.confirm
      sign_in member
      get project_ticket_draft_path(project, batch)
      expect(response).to redirect_to(new_project_ticket_draft_path(project))
      get new_project_ticket_draft_path(project)
      expect(response.body).not_to include(I18n.t("ticket_draft.unregistered"))
    end

    it "rejects users who have not joined the project" do
      invited = create_member(:not_accepted_invitation)
      invited.confirm
      sign_in invited
      get new_project_ticket_draft_path(project)
      expect(response).to redirect_to(root_url)
      expect { post_memo }.not_to change(TicketDraftBatch, :count)
    end
  end

  it "is deleted together with the project or the user" do
    TicketDraftBatch.create!(project: project, user: member, memo: "メモ")
    expect { project.destroy! }.to change(TicketDraftBatch, :count).to(0)
    TicketDraftBatch.create!(project: FactoryBot.create(:project), user: member, memo: "メモ")
    expect { member.destroy! }.to change(TicketDraftBatch, :count).to(0)
  end
end
