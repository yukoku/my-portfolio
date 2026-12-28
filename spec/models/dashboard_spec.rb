require 'rails_helper'

RSpec.describe Dashboard, type: :model do
  let(:today) { Time.zone.today }
  # factory が作る既存のプロジェクトとチケットの影響を受けないようにする
  let(:user) { FactoryBot.create(:user).tap { |u| u.project_members.destroy_all } }
  let(:project) { FactoryBot.create(:project, due_on: today + 30) }
  let(:dashboard) { described_class.new(user) }

  before { FactoryBot.create(:project_member, user: user, project: project) }

  # 過去の期日は検証で弾かれるため、検証を通さずに保存する
  def create_ticket(due_on:, project: self.project, assignee: user, finished: false)
    ticket = FactoryBot.build(:ticket, project: project, assignee: assignee, creator: user, due_on: due_on)
    ticket.save!(validate: false)
    finish(ticket) if finished
    ticket
  end

  def finish(ticket)
    metadata = ticket.project.ticket_metadata.find_by!(name: I18n.t("activerecord.attributes.ticket.status"))
    ticket.ticket_metadata_values.create!(ticket_metadata: metadata, value: "完了")
  end

  describe "期限切れと期限間近" do
    it "昨日までを期限切れ、今日から7日後までを期限間近とし、期日順に並べる" do
      in_a_week = create_ticket(due_on: today + 7)
      due_today = create_ticket(due_on: today)
      yesterday = create_ticket(due_on: today - 1)
      long_ago = create_ticket(due_on: today - 20)
      create_ticket(due_on: today + 8)
      create_ticket(due_on: nil)

      expect(dashboard.overdue_tickets).to eq [long_ago, yesterday]
      expect(dashboard.due_soon_tickets).to eq [due_today, in_a_week]
    end

    it "完了したチケットと、他の人が担当のチケットを含めない" do
      create_ticket(due_on: today - 1, finished: true)
      create_ticket(due_on: today, finished: true)
      create_ticket(due_on: today - 1, assignee: FactoryBot.create(:user))
      create_ticket(due_on: today, assignee: nil)

      expect(dashboard.overdue_tickets).to be_empty
      expect(dashboard.due_soon_tickets).to be_empty
    end

    it "招待を承諾していないプロジェクトのチケットを含めない" do
      pending_project = FactoryBot.create(:project)
      FactoryBot.create(:project_member, :not_accepted_invitation, user: user, project: pending_project)
      create_ticket(due_on: today - 1, project: pending_project)

      expect(dashboard.overdue_tickets).to be_empty
    end

    it "admin には、参加していないプロジェクトの担当チケットも含める" do
      user.update!(admin: true)
      ticket = create_ticket(due_on: today - 1, project: FactoryBot.create(:project))

      expect(dashboard.overdue_tickets).to eq [ticket]
    end
  end

  describe "#project_progresses" do
    it "担当者にかかわらず、プロジェクト内の全チケットで進捗を計算する" do
      create_ticket(due_on: today - 1, finished: true)
      create_ticket(due_on: today - 1, assignee: FactoryBot.create(:user))
      create_ticket(due_on: nil, assignee: nil)

      expect(dashboard.project_progresses.first)
        .to have_attributes(project: project, total: 3, finished: 1, overdue: 1, percentage: 33)
    end

    it "未完了が残っている間は 100% にせず、チケットがなければ 0% とする" do
      expect(described_class::ProjectProgress.new(total: 200, finished: 199).percentage).to eq 99
      expect(described_class::ProjectProgress.new(total: 200, finished: 200).percentage).to eq 100
      expect(dashboard.project_progresses.first).to have_attributes(total: 0, percentage: 0)
    end

    it "参加プロジェクトだけを、期日の近い順、期日なしは最後に並べる" do
      no_due = FactoryBot.create(:project, due_on: nil)
      sooner = FactoryBot.create(:project, due_on: today + 5)
      [no_due, sooner].each { |p| FactoryBot.create(:project_member, user: user, project: p) }
      FactoryBot.create(:project_member, :not_accepted_invitation, user: user, project: FactoryBot.create(:project))

      expect(dashboard.project_progresses.map(&:project)).to eq [sooner, project, no_due]
    end
  end
end
