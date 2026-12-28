class AddTicketHistoriesAndLockVersion < ActiveRecord::Migration[7.2]
  def change
    add_column :tickets, :lock_version, :integer, null: false, default: 0

    create_table :ticket_histories do |t|
      t.references :ticket, null: false, foreign_key: true
      t.references :user, foreign_key: true
      # 変更を保存した直後の tickets.lock_version
      t.integer :ticket_version, null: false
      t.json :details, null: false
      t.datetime :created_at, null: false
    end
  end
end
