require 'rails_helper'

RSpec.describe Ticket, type: :model do
  let(:project) { FactoryBot.create(:project) }
  describe "association" do
    describe "belongs_to" do
      it { is_expected.to belong_to(:project) }
      it { is_expected.to belong_to(:assignee).class_name("User").optional }
      it { is_expected.to belong_to(:creator).class_name("User").optional }
    end
    describe "has_many" do
      it { is_expected.to have_many(:comments) }
    end
  end

  it "is valid with title, description, due_on and project_id" do
    ticket = Ticket.create(
      title: "Test Ticket",
      description: "This is test ticket",
      due_on: 1.day.after,
      project_id: project.id)
    expect(ticket).to be_valid
  end

  it "is invalid without title" do
    [nil, "", " ", "\u3000"].each do |title|
      ticket = FactoryBot.build(:ticket, title: title, project: project)
      expect(ticket).to be_invalid
      expect(ticket.errors[:title]).to include(I18n.t("errors.messages.blank"))
    end
  end

  it "does not allow null title at the database level" do
    ticket = FactoryBot.create(:ticket, project: project)
    ticket.title = nil
    expect { ticket.save!(validate: false) }.to raise_error(ActiveRecord::NotNullViolation)
  end

  it "is valid with due on today" do
    ticket = FactoryBot.build(:ticket, due_on: Time.zone.now)
    ticket.project_id = project.id
    expect(ticket).to be_valid
  end

  it "is valid with empty due" do
    ticket = FactoryBot.build(:ticket, due_on: '')
    ticket.project_id = project.id
    expect(ticket).to be_valid
  end

  it "is invalid with due on past date" do
    ticket = FactoryBot.build(:ticket, due_on: 1.day.ago)
    ticket.valid?
    expect(ticket.errors[:due_on]).to include(I18n.t("errors.messages.on_or_after", restriction: Time.zone.today))
  end

  it "can be updated after its due date unless due_on is changed to another past date" do
    ticket = FactoryBot.create(:ticket, project: project)
    ticket.update_columns(due_on: 3.days.ago)
    ticket = Ticket.find(ticket.id)
    expect(ticket.update(title: "updated", due_on: ticket.due_on.to_s)).to eq(true)
    expect(ticket.update(due_on: 2.days.ago)).to eq(false)
  end

  describe "metadata options" do
    let(:ticket) { FactoryBot.create(:ticket, project: project) }
    let(:done) { option("status", "完了") }

    def option(kind, name)
      project.ticket_metadata.find_by!(kind: kind).options.find_by!(name: name)
    end

    it "sets the first status by default and leaves the others unset" do
      expect(ticket.status_option.name).to eq("未着手")
      expect(ticket.priority_option).to be_nil
      expect(ticket.attribute_option).to be_nil
    end

    it "changes options through the writers" do
      ticket.update!(status_option: done, priority_option: option("priority", "高い"))
      reloaded = Ticket.find(ticket.id)
      expect(reloaded.status_option).to eq(done)
      expect(reloaded.priority_option.name).to eq("高い")
      expect(reloaded).to be_closed
    end

    it "accepts options when created through a project" do
      created = project.tickets.create!(title: "t", status_option: done)
      expect(Ticket.find(created.id).status_option).to eq(done)
    end

    it "separates closed tickets from the others" do
      closed = FactoryBot.create(:ticket, project: project)
      closed.update!(status_option: done)
      expect(project.tickets.closed).to eq([closed])
      expect(project.tickets.not_closed).to eq([ticket])
      expect(project.tickets.with_metadata_option(done.id)).to eq([closed])
    end

    it "requires status" do
      expect(ticket.update(status_option: nil)).to eq(false)
    end

    it "rejects options of another metadata, another project, or that do not exist" do
      other = FactoryBot.create(:project).ticket_metadata.find_by!(kind: "status")
      value = ticket.ticket_metadata_values.first
      [option("priority", "高い").id, other.options.first.id, 0].each do |id|
        attributes = { id: value.id, ticket_metadata_option_id: id }
        expect(Ticket.find(ticket.id).update(ticket_metadata_values_attributes: [attributes])).to eq(false)
      end
      attributes = { ticket_metadata_id: other.id, ticket_metadata_option_id: other.options.first.id }
      expect(Ticket.find(ticket.id).update(ticket_metadata_values_attributes: [attributes])).to eq(false)
    end
  end

  describe "with attached files" do
    before do
      @ticket = FactoryBot.create(:ticket, project_id: project.id)
    end
    describe "validate with file size" do
      it "is valid with under 512KB file" do
        file_path = Rails.root.to_s + '/spec/support/test_files/test_512KB.png'
        File.open(file_path) { |f| @ticket.attached_files.attach(io: f, filename: "test.png", content_type: 'image/png')}
        @ticket.valid?
        expect(@ticket).to be_valid
      end
      it "is invalid with over 512KB file" do
        file_path = Rails.root.to_s + '/spec/support/test_files/test_513KB.png'
        File.open(file_path) { |f| @ticket.attached_files.attach(io: f, filename: "test.png", content_type: 'image/png')}
        @ticket.valid?
        expect(@ticket.errors[:file]).to include(I18n.t("errors.messages.file_too_large", file_size: "512Kbyte"))
      end
    end

    describe "validate with file count" do
      it "is valid with 10 attached files" do
        files = []
        10.times do |n|
          file_path = Rails.root.to_s + "/spec/support/test_files/test_#{(n + 1).to_s.rjust(2, '0')}.png"
          files << { io: File.open(file_path), filename: "test#{n + 1}.png" }
        end
        @ticket.attached_files.attach files
        @ticket.valid?
        expect(@ticket).to be_valid
      end
      it "is invalid with 11 attached files" do
        11.times do |n|
          file_path = Rails.root.to_s + "/spec/support/test_files/test_#{(n + 1).to_s.rjust(2, '0')}.png"
          File.open(file_path) { |f| @ticket.attached_files.attach(io: f, filename: "test#{n + 1}.png", content_type: 'image/png')}
        end
        @ticket.valid?
        expect(@ticket.errors[:file]).to include(I18n.t("errors.messages.file_too_many", file_count: 10))
      end
    end
  end

  describe ".order_by_due_on" do
    it "puts tickets without due_on first and sorts the same due_on by id" do
      later = FactoryBot.create(:ticket, project: project, due_on: 3.days.after)
      first_same = FactoryBot.create(:ticket, project: project, due_on: 2.days.after)
      second_same = FactoryBot.create(:ticket, project: project, due_on: 2.days.after)
      no_due_on = FactoryBot.create(:ticket, project: project, due_on: nil)
      first_same.update!(description: "updated")

      expect(project.tickets.order_by_due_on).to eq [no_due_on, first_same, second_same, later]
    end
  end

  it "keeps the order of comments after one is updated" do
    ticket = FactoryBot.create(:ticket, project: project)
    comments = Array.new(3) { FactoryBot.create(:comment, ticket: ticket, user: ticket.creator) }
    comments.first.update!(content: "updated")

    expect(ticket.reload.comments).to eq comments
  end

  it "searches title and description case-insensitively" do
    ticket = FactoryBot.create(:ticket, project: project, title: "Deploy App")

    expect(described_class.ransack(title_or_description_cont: "deploy").result).to eq [ticket]
  end
end
