require 'rails_helper'

RSpec.describe TicketUpdate do
  attr_accessor :saved

  let(:user) { FactoryBot.create(:user) }
  let(:project) { user.projects.first }
  let(:ticket) { project.tickets.first }
  let(:other_user) { FactoryBot.create(:user) }

  # 編集フォームを開いた時点の内容
  let!(:form) do
    { title: ticket.title, description: ticket.description, due_on: ticket.due_on.to_s,
      assignee_id: ticket.assignee_id.to_s, lock_version: ticket.lock_version.to_s,
      ticket_metadata_values_attributes: metadata_attributes }
  end

  def metadata_attributes
    fresh = Ticket.find(ticket.id)
    fresh.build_missing_metadata_values
    fresh.ticket_metadata_values.each_with_index.to_h do |value, i|
      [i.to_s, { id: value.id.to_s, ticket_metadata_id: value.ticket_metadata_id.to_s,
                 ticket_metadata_option_id: value.ticket_metadata_option_id.to_s }.compact_blank]
    end
  end

  def option(kind, name)
    project.ticket_metadata.find_by!(kind: kind).options.find_by!(name: name)
  end

  def choose(kind, name)
    id = project.ticket_metadata.find_by!(kind: kind).id.to_s
    values = form[:ticket_metadata_values_attributes].transform_values do |value|
      value[:ticket_metadata_id] == id ? value.merge(ticket_metadata_option_id: option(kind, name).id.to_s) : value
    end
    { ticket_metadata_values_attributes: values }
  end

  def other_saves(attributes)
    Current.set(user: other_user) { Ticket.find(ticket.id).update!(attributes) }
  end

  def submit(changes = {})
    described_class.new(Ticket.find(ticket.id), form.merge(changes)).tap { |update| self.saved = update.save }
  end

  it "saves when nobody else has updated the ticket" do
    update = submit({ title: "mine" }.merge(choose("priority", "高い")))
    expect(saved).to eq(true)
    expect(update).not_to be_conflict
    expect(ticket.reload.title).to eq("mine")
    expect(Ticket.find(ticket.id).priority_option.name).to eq("高い")
  end

  it "does not overwrite the same item and keeps both values for review" do
    other_saves(title: "theirs")
    update = submit(title: "mine")
    expect(saved).to eq(false)
    expect(ticket.reload.title).to eq("theirs")

    conflict = update.conflicts.first
    expect(update.conflicts.size).to eq(1)
    expect(conflict).to have_attributes(kept_mine: true, latest: "theirs")
    expect(conflict.history.user).to eq(other_user)
    expect(update.ticket.title).to eq("mine")
  end

  it "takes in items changed only by the other user" do
    other_saves(title: "theirs", status_option: option("status", "完了"))
    update = submit(description: "mine")
    expect(saved).to eq(false)
    expect(update.conflicts.map(&:kept_mine)).to eq([false, false])
    expect(update.ticket).to have_attributes(title: "theirs", description: "mine")
    expect(update.ticket.status_option.name).to eq("完了")

    # 確認して更新し直すと、両方の変更が残る
    expect(update.ticket.save).to eq(true)
    expect(ticket.reload).to have_attributes(title: "theirs", description: "mine")
  end

  it "detects a conflict when only options were changed" do
    other_saves(status_option: option("status", "完了"))
    update = submit(choose("status", "着手中"))
    expect(saved).to eq(false)
    expect(update.conflicts.first).to have_attributes(kept_mine: true, latest: "完了")
    expect(Ticket.find(ticket.id).status_option.name).to eq("完了")
  end

  it "handles an option that both users set for the first time" do
    other_saves(priority_option: option("priority", "低い"))
    update = submit(choose("priority", "高い"))
    expect(saved).to eq(false)
    expect(update.conflicts.first).to have_attributes(kept_mine: true, latest: "低い")
    expect(update.ticket.save).to eq(true)
    expect(Ticket.find(ticket.id).priority_option.name).to eq("高い")
  end

  it "saves without asking when the version changed but the content did not" do
    Ticket.find(ticket.id).touch
    submit(title: "mine")
    expect(saved).to eq(true)
    expect(ticket.reload.title).to eq("mine")
  end

  it "applies only the given items when no version is given" do
    other_saves(title: "theirs")
    update = described_class.new(Ticket.find(ticket.id), { description: "mine" })
    expect(update.save).to eq(true)
    expect(ticket.reload).to have_attributes(title: "theirs", description: "mine")
  end

  describe "attached files" do
    let(:file) { Rack::Test::UploadedFile.new(Rails.root.join("spec/support/test_files/test_02.png"), "image/png") }

    before do
      Rails.root.join("spec/support/test_files/test_01.png").open do |io|
        ticket.attached_files.attach(io: io, filename: "test_01.png")
      end
      form[:lock_version] = Ticket.find(ticket.id).lock_version
    end

    def file_names
      Ticket.find(ticket.id).attached_files.map { |attached| attached.filename.to_s }
    end

    it "keeps existing files when no file is selected" do
      submit(title: "mine", attached_files: [""])
      expect(saved).to eq(true)
      expect(file_names).to eq(["test_01.png"])
    end

    it "adds selected files to existing ones" do
      submit(attached_files: ["", file])
      expect(saved).to eq(true)
      expect(file_names).to contain_exactly("test_01.png", "test_02.png")
    end

    it "still reports the assignee change for notifications when files are added" do
      update = submit(assignee_id: other_user.id, attached_files: [file])
      expect(update.ticket).to be_saved_change_to_assignee_id
    end

    it "tells that selected files were not saved on a conflict" do
      other_saves(title: "theirs")
      update = submit(attached_files: [file])
      expect(saved).to eq(false)
      expect(update).to be_files_discarded
      expect(file_names).to eq(["test_01.png"])
    end
  end
end
