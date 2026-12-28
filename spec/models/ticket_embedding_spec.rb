require 'rails_helper'

RSpec.describe TicketEmbedding, type: :model do
  include ActiveJob::TestHelper

  let(:project) { FactoryBot.create(:project) }

  def create_ticket(title, **attributes)
    FactoryBot.create(:ticket, project: project, assignee: nil, creator: nil, title: title, **attributes)
  end

  describe "keeping the embedding up to date" do
    it "is created after a ticket is created" do
      ticket = perform_enqueued_jobs { create_ticket("ログインできない") }
      expect(ticket.reload.ticket_embedding.embedding.first).to eq(1.0)
    end

    it "is rebuilt when the title or the description changes" do
      ticket = perform_enqueued_jobs { create_ticket("ログインできない") }.reload
      perform_enqueued_jobs { ticket.update!(title: "請求書を出力したい") }
      expect(ticket.reload.ticket_embedding.embedding.first(2)).to eq([0.0, 1.0])
      perform_enqueued_jobs { ticket.update!(description: "写真も載せる") }
      expect(ticket.reload.ticket_embedding.embedding[2]).to be_positive
    end

    it "is not rebuilt when other fields change" do
      ticket = perform_enqueued_jobs { create_ticket("ログインできない") }.reload
      expect { ticket.update!(due_on: 3.days.from_now) }.not_to have_enqueued_job(TicketEmbeddingJob)
    end

    it "does not change the version or the history of the ticket" do
      ticket = create_ticket("ログインできない")
      expect { ticket.embed }.not_to(change { [ticket.reload.lock_version, ticket.updated_at, ticket.ticket_histories.count] })
    end

    it "does not save a vector of an old text when the ticket changes during the calculation" do
      ticket = create_ticket("ログインできない")
      allow(TextEmbedder.instance).to receive(:embed_passages).and_wrap_original do |original, texts|
        Ticket.find(ticket.id).update!(title: "請求書を出力したい")
        original.call(texts)
      end
      ticket.embed
      expect(described_class.where(ticket_id: ticket.id)).to be_empty
    end

    it "is deleted with the ticket" do
      ticket = create_ticket("ログインできない")
      ticket.embed
      expect { ticket.destroy! }.to change(described_class, :count).by(-1)
    end
  end

  describe "TicketEmbeddingJob" do
    it "does nothing when the ticket has been deleted" do
      ticket = create_ticket("ログインできない")
      ticket.destroy!
      expect { perform_enqueued_jobs }.not_to raise_error
      expect(described_class.count).to eq(0)
    end

    it "is retried when the model is not available" do
      ticket = create_ticket("ログインできない")
      allow(TextEmbedder.instance).to receive(:embed_passages).and_raise(TextEmbedder::Unavailable)
      expect { TicketEmbeddingJob.perform_now(ticket) }.to have_enqueued_job(TicketEmbeddingJob).with(ticket)
    end
  end

  describe "Ticket.embed_outdated" do
    it "embeds only tickets without a current embedding" do
      current = create_ticket("ログインできない")
      current.embed
      changed = create_ticket("ログインできない")
      changed.embed
      changed.update!(title: "請求書を出力したい")
      missing = create_ticket("写真を載せたい")

      expect(Ticket.where(project: project).embed_outdated).to eq(2)
      expect([current, changed, missing].map { |t| t.reload.embedding_current? }).to all(be(true))
      expect(Ticket.where(project: project).embed_outdated).to eq(0)
    end
  end

  describe "Ticket#similar_tickets" do
    let!(:ticket) { create_ticket("ログインできない") }

    it "returns tickets of the same project with a similar meaning, closest first" do
      partly = create_ticket("ログイン画面の写真")
      same = create_ticket("サインインに失敗する")
      create_ticket("請求書を出力したい")
      other_project = FactoryBot.create(:ticket, title: "ログインできない", assignee: nil, creator: nil)
      stub_const("TicketEmbeddable::SIMILAR_MAX_DISTANCE", 0.5)
      Ticket.embed_outdated

      expect(ticket.reload.similar_tickets).to eq([same, partly])
      expect(ticket.similar_tickets).not_to include(other_project)
    end

    it "is limited" do
      Array.new(TicketEmbeddable::SIMILAR_LIMIT + 1) { create_ticket("サインインに失敗する") }
      Ticket.embed_outdated
      expect(ticket.reload.similar_tickets.size).to eq(TicketEmbeddable::SIMILAR_LIMIT)
    end

    it "is empty before the ticket is embedded" do
      create_ticket("サインインに失敗する").embed
      expect(ticket.similar_tickets).to eq([])
    end
  end
end
