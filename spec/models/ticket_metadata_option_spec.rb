require 'rails_helper'

RSpec.describe TicketMetadataOption, type: :model do
  let(:project) { FactoryBot.create(:project) }
  let(:status) { project.ticket_metadata.find_by!(kind: "status") }
  let(:priority) { project.ticket_metadata.find_by!(kind: "priority") }

  def names(metadata)
    metadata.options.reload.map(&:name)
  end

  it "is created with default options for a new project" do
    expect(project.ticket_metadata.map(&:kind)).to match_array(%w[attribute status priority])
    expect(names(status)).to eq(%w[未着手 着手中 完了])
    expect(status.options.select(&:closed?).map(&:name)).to eq(["完了"])
  end

  it "requires a unique name within the same metadata" do
    option = status.options.build(name: "完了")
    expect(option).to be_invalid
    expect(priority.options.build(name: "完了")).to be_valid
    expect(status.options.build(name: "")).to be_invalid
  end

  it "allows closed only for status" do
    expect(priority.options.build(name: "x", closed: true)).to be_invalid
    expect(status.options.build(name: "x", closed: true)).to be_valid
  end

  it "is added to the end" do
    status.options.create!(name: "レビュー中")
    expect(names(status).last).to eq("レビュー中")
  end

  it "moves up and down, and stays at both ends" do
    status.options.last.move("up")
    expect(names(status)).to eq(%w[未着手 完了 着手中])
    status.options.first.move("up")
    status.options.last.move("down")
    expect(names(status)).to eq(%w[未着手 完了 着手中])
    status.options.first.move("down")
    expect(names(status)).to eq(%w[完了 未着手 着手中])
  end

  describe "destroy" do
    it "is rejected while a ticket uses the option" do
      ticket = FactoryBot.create(:ticket, project: project)
      expect(ticket.status_option.destroy).to eq(false)
      expect(status.options.reload.last.destroy).to be_truthy
    end

    it "is rejected for the last status" do
      status.options.first(2).each(&:destroy!)
      last = status.options.reload.first
      expect(last.destroy).to eq(false)
      expect(last.errors[:base]).to be_present
    end

    it "does not prevent the project from being destroyed" do
      FactoryBot.create(:ticket, project: project)
      expect { project.destroy! }.to change(described_class, :count).by(-13)
    end
  end
end
