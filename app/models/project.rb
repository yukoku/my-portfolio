class Project < ApplicationRecord
  has_many :project_members, -> { order(:id) }, dependent: :destroy, inverse_of: :project
  has_many :users, through: :project_members
  has_many :accepted_project_members, -> { accepted }, class_name: "ProjectMember"
  has_many :accepted_users, through: :accepted_project_members, source: :user
  has_many :tickets, dependent: :destroy
  has_many :ticket_draft_batches, dependent: :delete_all
  has_many :ticket_metadata, dependent: :destroy, class_name: "TicketMetadata"
  accepts_nested_attributes_for :project_members
  validates :name, presence: true, length: { maximum: 25 }
  validates_date :due_on, on_or_after: lambda { Time.zone.today }, allow_blank: true

  after_create :create_default_data_related_to_ticket

  # 閲覧など、参加者としての操作を許可するか（招待を承諾していないユーザーは含まない）
  def accessible_by?(user)
    user.admin? || project_members.accepted.exists?(user_id: user.id)
  end

  # 編集・削除・メンバー管理など、オーナーとしての操作を許可するか
  def manageable_by?(user)
    user.admin? || project_members.accepted.exists?(user_id: user.id, owner: true)
  end

  # 種別（attribute）、ステータス（status）、優先度（priority）の選択肢
  def metadata_options(kind)
    TicketMetadataOption.where(ticket_metadata: ticket_metadata.where(kind: kind)).order(:position, :id)
  end

private

  def create_default_data_related_to_ticket
    TicketMetadata.default_setting(self.id)
  end
end
