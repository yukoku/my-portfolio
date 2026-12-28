class CreateTicketEmbeddings < ActiveRecord::Migration[8.1]
  def change
    enable_extension "vector"

    create_table :ticket_embeddings do |t|
      t.references :ticket, null: false, foreign_key: true, index: { unique: true }
      # 次元数は TextEmbedder::DIMENSIONS と同じ
      t.vector :embedding, limit: 384, null: false
      t.string :source_digest, null: false
      t.timestamps
    end
  end
end
