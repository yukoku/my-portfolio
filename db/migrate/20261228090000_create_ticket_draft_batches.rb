class CreateTicketDraftBatches < ActiveRecord::Migration[8.1]
  def change
    create_table :ticket_draft_batches do |t|
      t.references :project, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.text :memo, null: false
      t.string :status, null: false, default: "pending"
      t.json :drafts, null: false, default: []
      t.timestamps
    end
  end
end
