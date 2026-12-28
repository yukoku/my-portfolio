class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable, :confirmable, :invitable

  has_many :project_members, dependent: :destroy
  has_many :projects, through: :project_members
  has_many :accepted_project_members, -> { accepted }, class_name: "ProjectMember"
  has_many :accepted_projects, through: :accepted_project_members, source: :project
  has_many :assigned_tickets, class_name: "Ticket", foreign_key: "assignee_id"
  has_many :created_tickets, class_name: "Ticket", foreign_key: "creator_id"
  has_many :comments, dependent: :destroy
  has_many :ticket_histories, dependent: :nullify
  has_many :ticket_draft_batches, dependent: :delete_all
  validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 50 }
  before_destroy :update_tickets_items_to_nil

  scope :confirmed, -> { where.not(confirmed_at: nil) }

  # 閲覧できるチケット。招待を承諾していない、または外されたプロジェクトの分は含まない
  def accessible_tickets
    admin? ? Ticket.all : Ticket.where(project_id: accepted_projects.select(:id))
  end

private

  def update_tickets_items_to_nil
    Ticket.where("creator_id = ?", self.id).update_all(creator_id: nil)
    Ticket.where("assignee_id = ?", self.id).update_all(assignee_id: nil)
  end
end
