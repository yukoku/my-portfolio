require 'rails_helper'

RSpec.describe "TicketMetadataOptions", type: :request do
  let(:user) { FactoryBot.create(:user) }
  let(:project) { user.projects.first }
  let(:status) { project.ticket_metadata.find_by!(kind: "status") }
  let(:index_path) { project_ticket_metadata_options_path(project) }

  before do
    user.confirm
    sign_in user
  end

  context "as a project owner" do
    it "shows the options" do
      get index_path
      expect(response).to have_http_status(200)
      expect(response.body).to include("着手中")
    end

    it "adds an option" do
      post index_path, params: { ticket_metadata_id: status.id, ticket_metadata_option: { name: "却下", closed: "1" } }
      expect(response).to redirect_to(index_path)
      expect(status.options.reload.last).to have_attributes(name: "却下", closed: true)
    end

    it "shows an error for a duplicated name" do
      expect do
        post index_path, params: { ticket_metadata_id: status.id, ticket_metadata_option: { name: "完了" } }
      end.not_to change(TicketMetadataOption, :count)
      follow_redirect!
      expect(response.body).to include("alert-danger")
    end

    it "updates, moves and deletes an option" do
      option = status.options.last
      patch project_ticket_metadata_option_path(project, option), params: { ticket_metadata_option: { name: "終了" } }
      patch move_project_ticket_metadata_option_path(project, option), params: { direction: "up" }
      expect(status.options.reload.map(&:name)).to eq(%w[未着手 終了 着手中])
      delete project_ticket_metadata_option_path(project, option)
      expect(status.options.reload.map(&:name)).to eq(%w[未着手 着手中])
    end

    it "does not delete an option in use" do
      option = project.tickets.first.status_option
      expect do
        delete project_ticket_metadata_option_path(project, option)
      end.not_to change(TicketMetadataOption, :count)
      follow_redirect!
      expect(response.body).to include("この選択肢を使っているチケットがあるので削除できません")
    end

    describe "with options of another project" do
      let(:other_status) { FactoryBot.create(:project).ticket_metadata.find_by!(kind: "status") }

      it "cannot delete an option" do
        expect do
          delete project_ticket_metadata_option_path(project, other_status.options.last)
        end.to raise_error(ActiveRecord::RecordNotFound)
      end

      it "cannot add an option" do
        expect do
          post index_path, params: { ticket_metadata_id: other_status.id, ticket_metadata_option: { name: "x" } }
        end.to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end

  context "as a member who is not an owner" do
    it "cannot see or change the options" do
      project.project_members.find_by!(user: user).update!(owner: false)
      option = status.options.last

      get index_path
      expect(response).to redirect_to(root_path)
      expect do
        post index_path, params: { ticket_metadata_id: status.id, ticket_metadata_option: { name: "x" } }
        patch project_ticket_metadata_option_path(project, option), params: { ticket_metadata_option: { name: "x" } }
        patch move_project_ticket_metadata_option_path(project, option), params: { direction: "up" }
        delete project_ticket_metadata_option_path(project, option)
      end.not_to(change { status.options.reload.map(&:name) })
    end
  end
end
