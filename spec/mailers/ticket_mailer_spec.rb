require 'rails_helper'

RSpec.describe TicketMailer, type: :mailer do
  let(:recipient) { FactoryBot.create(:user) }
  let(:actor) { FactoryBot.create(:user) }
  let(:project) { FactoryBot.create(:project, name: "A&B") }
  let(:ticket) { FactoryBot.create(:ticket, title: "ログイン <b>不具合</b>", project: project, assignee: recipient) }
  let(:ticket_url) { "http://localhost:3000/projects/#{project.id}/tickets/#{ticket.id}" }

  def text_body(mail)
    mail.text_part.decoded
  end

  def html_body(mail)
    mail.html_part.decoded
  end

  describe "#assigned_email" do
    let(:mail) { described_class.with(recipient: recipient, actor: actor, ticket: ticket).assigned_email }

    it "tells the recipient who assigned which ticket" do
      expect(mail.to).to eq([recipient.email])
      expect(mail.from).to eq(["noreply@secure-reef-34800.herokuapp.com"])
      expect(mail.subject).to eq("[A&B] 「ログイン <b>不具合</b>」の担当者になりました")
      expect(text_body(mail)).to include(actor.name, "A&B", ticket.title, ticket.due_on.to_s, ticket_url)
      expect(html_body(mail)).to include(actor.name, "A&amp;B", ERB::Util.h(ticket.title), ticket_url)
      expect(html_body(mail)).not_to include("<b>")
    end
  end

  describe "#commented_email" do
    let(:comment) { FactoryBot.create(:comment, user: actor, ticket: ticket, content: "確認しました\n<script>1</script>") }
    let(:mail) { described_class.with(recipient: recipient, comment: comment).commented_email }

    it "contains the comment and a link to the ticket" do
      expect(mail.to).to eq([recipient.email])
      expect(mail.subject).to eq("[A&B] 「ログイン <b>不具合</b>」にコメントが付きました")
      expect(text_body(mail)).to include(actor.name, "確認しました", "<script>1</script>", ticket_url)
      expect(html_body(mail)).to include(actor.name, "確認しました", "&lt;script&gt;", ticket_url)
      expect(html_body(mail)).not_to include("<script>")
    end
  end
end
