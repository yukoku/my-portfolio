require 'rails_helper'

RSpec.describe "Ticket notifications", type: :request do
  let(:project) { FactoryBot.create(:project) }
  let(:actor) { create_member }
  let(:member) { create_member }
  let(:invited_user) { create_member(:not_accepted_invitation) }
  let(:outsider) { FactoryBot.create(:user) }

  before do
    actor.confirm
    sign_in actor
  end

  def create_member(*traits)
    user = FactoryBot.create(:user)
    FactoryBot.create(:project_member, *traits, user: user, project: project, owner: false)
    user
  end

  def create_ticket(**attributes)
    FactoryBot.create(:ticket, project: project, creator: actor, assignee: nil, **attributes)
  end

  def assigned_mail_to(user)
    have_enqueued_mail(TicketMailer, :assigned_email)
      .with(a_hash_including(params: a_hash_including(recipient: user, actor: actor)))
  end

  def commented_mail_to(user)
    have_enqueued_mail(TicketMailer, :commented_email)
      .with(a_hash_including(params: a_hash_including(recipient: user)))
  end

  describe "assigning a ticket" do
    def post_ticket(**attributes)
      post project_tickets_path(project), params: { ticket: { title: "title", **attributes } }
    end

    def patch_ticket(ticket, **attributes)
      patch project_ticket_path(project, ticket), params: { ticket: attributes }
    end

    it "notifies the assignee of a new ticket" do
      expect { post_ticket(assignee_id: member.id) }.to assigned_mail_to(member).once
    end

    it "notifies only the new assignee when the assignee changes" do
      ticket = create_ticket(assignee: create_member)
      expect { patch_ticket(ticket, assignee_id: member.id) }
        .to have_enqueued_mail(TicketMailer, :assigned_email).once.and assigned_mail_to(member)
    end

    it "notifies the new assignee when files are attached at the same time" do
      ticket = create_ticket
      file = Rack::Test::UploadedFile.new(Rails.root.join('spec/support/test_files/test_01.png'), 'image/png')
      expect { patch_ticket(ticket, assignee_id: member.id, attached_files: [file]) }
        .to assigned_mail_to(member).once
    end

    it "does not notify when the assignee stays the same or is removed" do
      ticket = create_ticket(assignee: member)
      expect do
        patch_ticket(ticket, title: "new title", assignee_id: member.id)
        patch_ticket(ticket, assignee_id: "")
      end.not_to have_enqueued_mail(TicketMailer)
    end

    it "does not notify when the ticket cannot be saved" do
      ticket = create_ticket
      expect do
        post_ticket(title: "", assignee_id: member.id)
        patch_ticket(ticket, title: "", assignee_id: member.id)
      end.not_to have_enqueued_mail(TicketMailer)
    end

    it "does not notify yourself or users who cannot see the ticket" do
      expect do
        [actor, invited_user, outsider].each { |user| post_ticket(assignee_id: user.id) }
      end.not_to have_enqueued_mail(TicketMailer)
    end
  end

  describe "commenting on a ticket" do
    def post_comment(ticket, content: "comment")
      post project_ticket_comments_path(project, ticket), params: { comment: { content: content } }
    end

    it "notifies the assignee and the creator" do
      creator = create_member
      ticket = create_ticket(creator: creator, assignee: member)
      expect { post_comment(ticket) }
        .to have_enqueued_mail(TicketMailer, :commented_email).twice
        .and commented_mail_to(creator).and commented_mail_to(member)
    end

    it "sends one mail when the assignee is also the creator" do
      ticket = create_ticket(creator: member, assignee: member)
      expect { post_comment(ticket) }.to commented_mail_to(member).once
    end

    it "does not notify the commenter or users who cannot see the ticket" do
      tickets = [create_ticket(assignee: actor), create_ticket(assignee: nil),
                 create_ticket(creator: outsider, assignee: invited_user)]
      expect { tickets.each { |ticket| post_comment(ticket) } }.not_to have_enqueued_mail(TicketMailer)
    end

    it "does not notify when the comment is invalid" do
      ticket = create_ticket(assignee: member)
      expect { post_comment(ticket, content: "") }.not_to have_enqueued_mail(TicketMailer)
    end
  end
end
