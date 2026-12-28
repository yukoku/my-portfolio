class ProjectMember < ApplicationRecord
  belongs_to :user
  belongs_to :project
  validates :user_id, uniqueness: { scope: :project_id }

  scope :accepted, -> { where(accepted_project_invitation: true) }
end
