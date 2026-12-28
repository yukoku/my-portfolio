require 'rails_helper'

RSpec.describe "Tickets", type: :request do
  include ActionDispatch::TestProcess::FixtureFile
  before do
    @user = FactoryBot.create(:user)
    @user.confirm
    sign_in @user
    @project = @user.projects.first
    @another_project = FactoryBot.create(:project)
    @ticket = @project.tickets.first
  end

  def set_attributes(ticket_attribute)
    ticket_attribute[:assignee_id] = @user.id
    ticket_attribute[:creator_id] = @user.id
    ticket_attribute[:project_id] = @project.id
  end

  def title_blank_message
    I18n.t("errors.format",
           attribute: Ticket.human_attribute_name(:title),
           message: I18n.t("errors.messages.blank"))
  end

  describe "GET #index" do
    it "responds successfully" do
      get tickets_path(@project)
      expect(response).to have_http_status(200)
    end
  end

  describe "GET #show" do
    context "by a project member" do
      it "responds successfully" do
        get project_ticket_path(@project, @ticket)
        expect(response).to have_http_status(200)
      end
    end

    context "by not a project member" do
      it "redirect to root path" do
        get project_ticket_path(@another_project, @ticket)
        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "GET #new" do
    it "responds successfully" do
      get new_project_ticket_path(@project)
      expect(response).to have_http_status(200)
    end
  end

  describe "POST #create" do
    context "with valid attributes" do
      it "add a ticket" do
        ticket_attribute = FactoryBot.attributes_for(:ticket)
        set_attributes(ticket_attribute)
        expect {
          post project_tickets_path(@project), params: { ticket: ticket_attribute }
        }.to change(@project.tickets, :count).by(1)
        expect(response).to redirect_to(project_ticket_path(@project, @project.tickets.last.id))
      end
    end

    context "with invalid attributes" do
      it "fails to add a ticket" do
        ticket_attribute = FactoryBot.attributes_for(:ticket)
        set_attributes(ticket_attribute)
        ticket_attribute[:due_on] = 1.day.ago
        expect {
          post project_tickets_path(@project), params: { ticket: ticket_attribute }
        }.to_not change(@project.tickets, :count)
      end

      it "fails to add a ticket with empty title and shows an error" do
        ticket_attribute = FactoryBot.attributes_for(:ticket)
        set_attributes(ticket_attribute)
        ticket_attribute[:title] = ""
        expect {
          post project_tickets_path(@project), params: { ticket: ticket_attribute }
        }.to_not change(Ticket, :count)
        expect(response.body).to include(title_blank_message)
      end
    end
  end

  describe "GET #edit" do
    it "responds successfully" do
      get edit_project_ticket_path(@project, @ticket)
      expect(response).to have_http_status(200)
    end
  end

  describe "PATCH #update" do
    context "with valid attributes" do
      it "success to update ticket" do
        file_path = Rails.root.to_s + '/spec/support/test_files/test_01.png'
        expect {
          @ticket.description += "test"
          File.open(file_path) { |f| @ticket.attached_files.attach(io: f, filename: "test.png", content_type: 'image/png')}
          patch project_ticket_path(@project, @ticket), params: { ticket: @ticket.attributes }
          @ticket.reload
        }.to change { @ticket.description }
        expect(response).to redirect_to(project_ticket_path(@project, @ticket))
      end
    end
    context "with invalid attributes" do
      it "fails to update ticket" do
        expect {
          @ticket.due_on = 1.day.ago
          patch project_ticket_path(@project, @ticket), params: { ticket: @ticket.attributes }
          @ticket.reload
        }.to_not change { @ticket.due_on }
      end

      it "fails to update ticket with empty title and shows an error" do
        expect {
          patch project_ticket_path(@project, @ticket), params: { ticket: { title: "" } }
          @ticket.reload
        }.to_not change { @ticket.title }
        expect(response.body).to include(title_blank_message)
        # パンくずには保存済みのタイトルが残る
        expect(response.body).to include(">#{@ticket.title}</a>")
      end
    end
    context "with another project" do
      it "does not update ticket" do
        project = FactoryBot.create(:project)
        expect {
          @project.due_on = 2.day.after
          patch project_ticket_path(project, @ticket), params: { ticket: @ticket.attributes }
          @ticket.reload
        }.to_not change { @ticket }
      end
    end
    context "when another user has updated the ticket" do
      before do
        @other_user = FactoryBot.create(:user)
        @version = @ticket.lock_version
        Current.set(user: @other_user) { Ticket.find(@ticket.id).update!(title: "their title") }
      end

      it "shows the conflict without overwriting, then updates after confirmation" do
        patch project_ticket_path(@project, @ticket),
              params: { ticket: { title: "my title", lock_version: @version } }
        expect(response).to have_http_status(:conflict)
        expect(response.body).to include(I18n.t("ticket.conflict.title"), @other_user.name, "their title", "my title")
        expect(@ticket.reload.title).to eq("their title")

        latest_version = Nokogiri::HTML(response.body).at_css("input[name='ticket[lock_version]']")["value"]
        patch project_ticket_path(@project, @ticket),
              params: { ticket: { title: "my title", lock_version: latest_version } }
        expect(response).to redirect_to(project_ticket_path(@project, @ticket))
        expect(@ticket.reload.title).to eq("my title")
      end
    end
    it "records the signed in user and shows the history" do
      patch project_ticket_path(@project, @ticket), params: { ticket: { title: "<b>new</b>" } }
      expect(@ticket.ticket_histories.last.user).to eq(@user)
      get project_ticket_path(@project, @ticket)
      history = Nokogiri::HTML(response.body).at_css(".ticket-history li").text
      expect(history).to include(@user.name, "タイトル", "MyString", "<b>new</b>")
    end
    context "with attached files" do
      context "512KB size file" do
        it "success to update ticket" do
          file_path = Rails.root.to_s + '/spec/support/test_files/test_512KB.png'
          expect {
            File.open(file_path) { |f| @ticket.attached_files.attach(io: f, filename: "test.png", content_type: 'image/png')}
            patch project_ticket_path(@project, @ticket), params: { ticket: @ticket.attributes }
            @ticket.reload
          }.to change(@ticket.attached_files, :count).by(1)
          expect(response).to redirect_to(project_ticket_path(@project, @ticket))
        end
      end
      context "over 512KB size file" do
        it "fails to update ticket for file size validation" do
          file = fixture_file_upload(Rails.root.join('spec/support/test_files/test_513KB.png'), 'image/png')
          patch project_ticket_path(@project, @ticket), params: { ticket: { attached_files: [file] } }
          @ticket.reload
          expect(response.body.include?(I18n.t("errors.messages.file_too_large", file_size: "512Kbyte"))).to eq(true)
        end
      end
      context "too many files" do
        it "fails to update ticket for file count validation" do
          files = []
          11.times do |n|
            files += [fixture_file_upload(Rails.root.join("spec/support/test_files/test_#{(n + 1).to_s.rjust(2, '0')}.png"), 'image/png')]
          end
          patch project_ticket_path(@project, @ticket), params: { ticket: { attached_files: files } }
          @ticket.reload
          expect(response.body.include?(I18n.t("errors.messages.file_too_many", file_count: 10))).to eq(true)
        end
      end
    end
  end

  describe "DELETE #destroy" do
    context "by a project member" do
      it "delete a ticket" do
        expect {
          delete project_ticket_path(@project, @ticket)
        }.to change(@project.tickets, :count).by(-1)
      end
    end

    context "by not a project member" do
      it "does not delete a ticket" do
        sign_out @user
        user = FactoryBot.create(:user)
        user.confirm
        sign_in user
        expect {
          delete project_ticket_path(@project, @ticket)
        }.to_not change(@project.tickets, :count)
        expect(response).to redirect_to(root_path)
      end
    end

    context "with another project" do
      it "does not delete a ticket" do
        expect {
          delete project_ticket_path(@another_project, @ticket)
        }.to_not change(@project.tickets, :count)
        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "DELETE #destroy_attached_file" do
    def setup_attached_file
      file_path = Rails.root.to_s + '/spec/support/test_files/test_01.png'
      File.open(file_path) { |f| @ticket.attached_files.attach(io: f, filename: "test.png", content_type: 'image/png')}
      @ticket.save
    end
    it "delete an attached file" do
      setup_attached_file
      attached_file_id = @ticket.attached_files.first.id
      expect {
        delete destroy_attached_file_project_ticket_path(@project, @ticket, attached_file_id: attached_file_id)
        @ticket.reload
      }.to change(@ticket.attached_files, :count).by(-1)
      expect(response).to redirect_to(project_ticket_url(@project, @ticket))
    end
  end

  describe "metadata options" do
    def option(kind, name)
      @project.ticket_metadata.find_by!(kind: kind).options.find_by!(name: name)
    end

    def value_params(option)
      { ticket_metadata_id: option.ticket_metadata_id, ticket_metadata_option_id: option.id }
    end

    it "creates and updates a ticket with selected options" do
      values = [value_params(option("status", "着手中")), value_params(option("priority", "高い"))]
      post project_tickets_path(@project), params: { ticket: { title: "t", ticket_metadata_values_attributes: values } }
      ticket = @project.tickets.order(:id).last
      expect([ticket.status_option.name, ticket.priority_option.name]).to eq(%w[着手中 高い])

      status = ticket.ticket_metadata_values.find_by!(ticket_metadata_id: values.first[:ticket_metadata_id])
      values = [value_params(option("status", "完了")).merge(id: status.id)]
      patch project_ticket_path(@project, ticket), params: { ticket: { ticket_metadata_values_attributes: values } }
      expect(Ticket.find(ticket.id)).to be_closed
    end

    it "keeps every select in the form after an error" do
      post project_tickets_path(@project), params: { ticket: { title: "" } }
      expect(response.body.scan(/<select[^>]*ticket_metadata_option_id/).size).to eq(3)
    end

    it "updates an overdue ticket" do
      @ticket.update_columns(due_on: 1.week.ago)
      patch project_ticket_path(@project, @ticket),
            params: { ticket: { title: "late", due_on: @ticket.due_on.to_s } }
      expect(@ticket.reload.title).to eq("late")
    end

    it "filters the tickets of a project" do
      @ticket.update!(title: "finished", status_option: option("status", "完了"), priority_option: option("priority", "高い"))
      FactoryBot.create(:ticket, project: @project, title: "remaining", assignee: @user)

      {
        { completion: "closed" } => %w[finished],
        { completion: "not_closed" } => %w[remaining],
        { with_status_option: option("status", "完了").id, with_priority_option: option("priority", "高い").id } => %w[finished],
        { with_status_option: option("status", "完了").id, with_priority_option: option("priority", "低い").id } => [],
        { assignee_id_eq: @user.id, completion: "" } => %w[finished remaining]
      }.each do |query, titles|
        get project_path(@project), params: { q: query }
        shown = %w[finished remaining].select { |title| response.body.include?(">#{title}</a>") }
        expect(shown).to eq(titles), "#{query}: #{shown}"
      end
    end

    it "filters assigned tickets by completion and strikes out closed ones" do
      @ticket.update!(title: "finished", status_option: option("status", "完了"))
      get tickets_path(@user), params: { q: { completion: "closed" } }
      expect(response.body).to match(/ticket-title-closed[^>]*>finished/)
      get tickets_path(@user), params: { q: { completion: "not_closed" } }
      expect(response.body).to_not include("finished")
    end

    # MySQL の id は 1 から始まり、ransack は "1" を true に変換し得るので、id が 1 の選択肢でも確認する
    it "filters by an option whose id is 1" do
      TicketMetadataOption.where(id: 1).delete_all
      done = option("status", "完了")
      done.update_columns(id: 1)
      @ticket.update!(title: "finished", status_option: option("status", "完了"))
      get project_path(@project), params: { q: { with_status_option: "1" } }
      expect(response.body).to include(">finished</a>")
    end
  end

  context "as an invited user who has not accepted the invitation" do
    before do
      @invited_user = FactoryBot.create(:user)
      @invited_user.confirm
      @project_member = FactoryBot.create(:project_member, :not_accepted_invitation,
                                          user: @invited_user, project: @project, owner: false)
      sign_in @invited_user
    end

    it "cannot see a ticket" do
      get project_ticket_path(@project, @ticket)
      expect(response).to redirect_to(root_path)
    end

    it "cannot open the new and edit pages" do
      get new_project_ticket_path(@project)
      expect(response).to redirect_to(root_path)
      get edit_project_ticket_path(@project, @ticket)
      expect(response).to redirect_to(root_path)
    end

    it "cannot create a ticket" do
      expect {
        post project_tickets_path(@project), params: { ticket: { title: "title" } }
      }.to_not change(Ticket, :count)
      expect(response).to redirect_to(root_path)
    end

    it "cannot update a ticket" do
      expect {
        patch project_ticket_path(@project, @ticket), params: { ticket: { title: "another title" } }
      }.to_not change { @ticket.reload.title }
      expect(response).to redirect_to(root_path)
    end

    it "cannot delete a ticket" do
      expect {
        delete project_ticket_path(@project, @ticket)
      }.to_not change(Ticket, :count)
      expect(response).to redirect_to(root_path)
    end

    it "cannot delete an attached file" do
      Rails.root.join('spec/support/test_files/test_01.png').open do |f|
        @ticket.attached_files.attach(io: f, filename: "test.png", content_type: 'image/png')
      end
      expect {
        delete destroy_attached_file_project_ticket_path(@project, @ticket,
                                                         attached_file_id: @ticket.attached_files.first.id)
      }.to_not have_enqueued_job(ActiveStorage::PurgeJob)
      expect(response).to redirect_to(root_path)
    end

    it "lists an assigned ticket only after accepting the invitation" do
      @ticket.update!(title: "assigned before accepting", assignee: @invited_user)
      get tickets_path(@invited_user)
      expect(response).to have_http_status(200)
      expect(response.body).to_not include("assigned before accepting")

      @project_member.update!(accepted_project_invitation: true)
      get tickets_path(@invited_user)
      expect(response.body).to include("assigned before accepting")
      get project_ticket_path(@project, @ticket)
      expect(response).to have_http_status(200)
    end
  end
end
