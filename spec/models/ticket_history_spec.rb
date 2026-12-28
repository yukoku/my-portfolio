require 'rails_helper'

RSpec.describe TicketHistory, type: :model do
  let(:user) { FactoryBot.create(:user) }
  let(:project) { user.projects.first }
  let(:ticket) { Ticket.find(project.tickets.first.id) }

  before { Current.user = user }

  def last_changes
    ticket.ticket_histories.newest_first.first.changes_list.map { |c| [c.label, c.before, c.after] }
  end

  def option(kind, name)
    project.ticket_metadata.find_by!(kind: kind).options.find_by!(name: name)
  end

  def attach(name)
    Rails.root.join("spec/support/test_files/#{name}").open do |file|
      ticket.attached_files.attach(io: file, filename: name, content_type: "image/png")
    end
  end

  it "does not record the creation" do
    expect(ticket.ticket_histories).to be_empty
  end

  it "records who changed what" do
    other = FactoryBot.create(:user)
    due_on = ticket.due_on
    ticket.update!(title: "new title", assignee: other, due_on: due_on + 1)
    expect(ticket.ticket_histories.last.user).to eq(user)
    expect(last_changes).to eq([["タイトル", "MyString", "new title"],
                                ["担当者", user.name, other.name],
                                ["期日", due_on.to_s, (due_on + 1).to_s]])
  end

  it "records options by name and advances lock_version" do
    done = option("status", "完了")
    expect { ticket.update!(status_option: done) }.to change { Ticket.find(ticket.id).lock_version }.by(1)
    expect(last_changes).to eq([%w[ステータス 未着手 完了]])

    done.update!(name: "リリース済み")
    expect(last_changes).to eq([%w[ステータス 未着手 完了]])
  end

  it "records attached files that are added and removed" do
    attach("test_01.png")
    expect(last_changes).to eq([["添付ファイル", "", "test_01.png"]])
    attach("test_02.png")
    expect(last_changes).to eq([["添付ファイル", "test_01.png", "test_01.png\ntest_02.png"]])
    ticket.remove_attached_file(ticket.attached_files.first)
    expect(last_changes).to eq([["添付ファイル", "test_01.png\ntest_02.png", "test_02.png"]])
    expect(ticket.ticket_histories.last.ticket_version).to eq(Ticket.find(ticket.id).lock_version)
  end

  it "ignores saves without visible changes" do
    ticket.update!(description: "a\nb")
    expect do
      ticket.save!
      ticket.update!(description: "a\r\nb")
    end.not_to change(described_class, :count)
  end

  it "does not record a failed update" do
    expect { ticket.update(title: "") }.not_to change(described_class, :count)
  end

  it "remains after the user is deleted" do
    editor = FactoryBot.create(:user)
    Current.user = editor
    ticket.update!(title: "new title")
    editor.destroy!
    expect(ticket.ticket_histories.last.user).to be_nil
  end

  it "is deleted with the ticket, even with attached files" do
    attach("test_01.png")
    expect { Ticket.find(ticket.id).destroy! }.to change(described_class, :count).by(-1)
  end

  it "does not prevent the project from being deleted" do
    attach("test_01.png")
    expect { Project.find(project.id).destroy! }.to change(described_class, :count).by(-1)
  end
end
