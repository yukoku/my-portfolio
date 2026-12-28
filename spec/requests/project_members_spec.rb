
require 'rails_helper'

RSpec.describe "ProjectMembers", type: :request do
  def extract_confirmation_url(mail)
    body = mail.body.encoded
    body[/http[s:][^"]+/]
  end

  before do
    @owner = FactoryBot.create(:user)
    @owner.confirm
    sign_in @owner
  end

  context "as invited by a project owner" do
    let(:owned_project_relation) { @owner.project_members.where(owner: true).first }
    let(:unaccepted_invitation_user) {
      user = FactoryBot.create(:user)
      user.project_members.create(project_id: owned_project_relation.project_id)
      user }
    let(:member) {
      user = FactoryBot.create(:user)
      user.project_members.create(project_id: owned_project_relation.project_id,
                                  accepted_project_invitation: true)
      user }

    describe "Get #new" do
      it "responds successfully" do
        get new_project_member_path(project_id: owned_project_relation.project_id)
        expect(response).to have_http_status(200)
      end
    end

    describe "Post #create" do
      context "with valid attributes" do
        it "responds successfully" do
          user = FactoryBot.create(:user)
          project_member_attribute = FactoryBot.attributes_for(:project_member, user_id: user.id)
          expect {
            post project_members_path(project_id: owned_project_relation.project_id), params: { project_member: project_member_attribute }
          }.to change(ProjectMember.where(project_id: owned_project_relation.project_id), :count).by(1)
        end
      end
      context "with invalid attributes" do
        it "does not add a member" do
          user = FactoryBot.create(:user)
          project_member_attribute = FactoryBot.attributes_for(:project_member, user_id: nil)
          expect {
            post project_members_path(project_id: owned_project_relation.project_id), params: { project_member: project_member_attribute }
          }.to_not change(ProjectMember.where(project_id: owned_project_relation.project_id), :count)
        end
      end
    end

    # edit の正常系には認証トークンが必要なためfeaturesスペックでテストする
    describe "Get #edit" do
      context "with invalid token" do
        it "redirect to root url" do
          get edit_project_member_path(project_id: owned_project_relation.project_id, id: unaccepted_invitation_user.project_members.first.id)
          expect(response).to redirect_to(root_path)
        end
      end
    end

    describe "Patch #update" do
      context "with invalid token" do
        it "redirect to root url" do
          patch project_member_path(project_id: owned_project_relation.project_id, id: unaccepted_invitation_user.project_members.first.id)
          expect(response).to redirect_to(root_path)
        end
      end
    end

    describe "Delete #destroy" do
        it "delete a member relationship" do
          project_id = owned_project_relation.project_id
          project_member = member.project_members.find_by(project_id: project_id)
          expect {
            delete project_member_path(project_id: project_id, id: project_member.id)
          }.to change(member.project_members, :count).by(-1)
        end
      end
    end

  context "invite already invited member" do
    let(:owned_project_relation) { @owner.project_members.where(owner: true).first }
    let(:member) {
      user = FactoryBot.create(:user)
      user.project_members.create(project_id: owned_project_relation.project_id,
                                  accepted_project_invitation: true)
      user }
    describe "Post #create" do
      context "with valid attributes" do
        it "does not create new membership" do
          project_member_attribute = FactoryBot.attributes_for(:project_member, user_id: member.id)
          expect {
            post project_members_path(project_id: owned_project_relation.project_id), params: { project_member: project_member_attribute }
          }.to_not change(ProjectMember.where(project_id: owned_project_relation.project_id), :count)
        end
      end
    end
  end

  describe "Delete #destroy authorization" do
    let(:project) { @owner.project_members.find_by(owner: true).project }
    let(:other_project) { FactoryBot.create(:project) }
    let!(:project_member) { FactoryBot.create(:project_member, project: project, owner: false) }
    let!(:other_project_member) { FactoryBot.create(:project_member, project: other_project, owner: false) }

    it "does not let an owner delete a member of another project" do
      expect {
        delete project_member_path(project_id: project.id, id: other_project_member.id)
      }.to_not change(ProjectMember, :count)
      expect(response).to redirect_to(root_path)
    end

    it "does not let an admin delete a member through a different project" do
      admin = FactoryBot.create(:user, :admin_user)
      admin.confirm
      sign_in admin
      expect {
        delete project_member_path(project_id: project.id, id: other_project_member.id)
      }.to_not change(ProjectMember, :count)
      expect(response).to redirect_to(root_path)
    end

    it "lets an admin delete a member of the project" do
      admin = FactoryBot.create(:user, :admin_user)
      admin.confirm
      sign_in admin
      expect {
        delete project_member_path(project_id: project.id, id: project_member.id)
      }.to change(project.project_members, :count).by(-1)
      expect(response).to redirect_to(project_path(project))
    end

    it "does not let a member who is not an owner delete a member" do
      member = FactoryBot.create(:user)
      member.confirm
      FactoryBot.create(:project_member, user: member, project: project, owner: false)
      sign_in member
      expect {
        delete project_member_path(project_id: project.id, id: project_member.id)
      }.to_not change(ProjectMember, :count)
      expect(response).to redirect_to(root_path)
    end
  end
end
