require 'rails_helper'

RSpec.describe TicketDraftWriter do
  subject(:writer) { described_class.new(project, "メモの内容", today: Date.new(2026, 12, 28)) }

  let(:project) { FactoryBot.create(:project) }
  let(:member) { FactoryBot.create(:user) }
  let(:invited_user) { FactoryBot.create(:user) }
  let(:llm) { LocalLlm.instance }

  before do
    FactoryBot.create(:project_member, user: member, project: project, owner: false)
    FactoryBot.create(:project_member, :not_accepted_invitation, user: invited_user, project: project, owner: false)
  end

  def option(kind, name)
    project.metadata_options(kind).find_by!(name: name)
  end

  it "turns the names chosen by the AI into ids of the project" do
    llm.respond_with({ title: " 直す ", description: "説明", assignee: member.name, attribute: "バグ", priority: "高い",
                       deadline_words: "水曜まで", due_on: "2026-12-30" })
    expect(writer.drafts).to eq(
      [{ "title" => "直す", "description" => "説明", "assignee_id" => member.id,
         "attribute_option_id" => option("attribute", "バグ").id, "priority_option_id" => option("priority", "高い").id,
         "due_on" => "2026-12-30", "deadline_words" => "水曜まで" }]
    )
  end

  it "leaves unknown names, past dates and invalid dates unset" do
    llm.respond_with({ title: "a", assignee: invited_user.name, priority: "最高", due_on: "2026-12-27" },
                     { title: "b", due_on: "2026-02-30" })
    expect(writer.drafts.map { |draft| draft.values_at("assignee_id", "priority_option_id", "due_on") })
      .to eq([[nil, nil, nil], [nil, nil, nil]])
  end

  it "drops drafts without a title and returns nothing when there is no work" do
    llm.respond_with({ title: "" })
    expect(writer.drafts).to be_empty
    LocalLlm.instance = FakeLocalLlm.new
    expect(writer.drafts).to be_empty
  end

  it "offers only accepted members, and gives the dates of the coming weeks" do
    writer.drafts
    request = llm.requests.first
    expect(request[:prompt]).to include("メモの内容")
    expect(request[:schema].to_json).to include(member.name.to_json)
    expect(request[:schema].to_json).not_to include(invited_user.name.to_json)
    expect(request[:system]).to include("今日: 2026-12-28（月曜）", "明日: 2026-12-29")
    expect(request[:system]).to match(/^来週: 月曜=2027-01-04.*日曜=2027-01-10$/)
  end
end
