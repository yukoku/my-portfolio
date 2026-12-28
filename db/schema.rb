# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_28_090000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.bigint "byte_size", null: false
    t.string "checksum", null: false
    t.datetime "created_at", precision: nil, null: false
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "comments", force: :cascade do |t|
    t.text "content"
    t.bigint "ticket_id"
    t.bigint "user_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["ticket_id"], name: "index_comments_on_ticket_id"
    t.index ["user_id"], name: "index_comments_on_user_id"
  end

  create_table "project_members", force: :cascade do |t|
    t.bigint "user_id"
    t.bigint "project_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "accepted_project_invitation", default: false
    t.string "project_invitation_token"
    t.boolean "owner", default: false
    t.index ["project_id"], name: "index_project_members_on_project_id"
    t.index ["project_invitation_token"], name: "index_project_members_on_project_invitation_token", unique: true
    t.index ["user_id"], name: "index_project_members_on_user_id"
  end

  create_table "projects", force: :cascade do |t|
    t.string "name"
    t.text "description"
    t.date "due_on"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "ticket_draft_batches", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.text "memo", null: false
    t.string "status", default: "pending", null: false
    t.json "drafts", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_ticket_draft_batches_on_project_id"
    t.index ["user_id"], name: "index_ticket_draft_batches_on_user_id"
  end

  create_table "ticket_embeddings", force: :cascade do |t|
    t.bigint "ticket_id", null: false
    t.vector "embedding", limit: 384, null: false
    t.string "source_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ticket_id"], name: "index_ticket_embeddings_on_ticket_id", unique: true
  end

  create_table "ticket_histories", force: :cascade do |t|
    t.bigint "ticket_id", null: false
    t.bigint "user_id"
    t.integer "ticket_version", null: false
    t.json "details", null: false
    t.datetime "created_at", null: false
    t.index ["ticket_id"], name: "index_ticket_histories_on_ticket_id"
    t.index ["user_id"], name: "index_ticket_histories_on_user_id"
  end

  create_table "ticket_metadata", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "kind"
    t.index ["project_id", "kind"], name: "index_ticket_metadata_on_project_id_and_kind", unique: true
    t.index ["project_id"], name: "index_ticket_metadata_on_project_id"
  end

  create_table "ticket_metadata_options", force: :cascade do |t|
    t.bigint "ticket_metadata_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.boolean "closed", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ticket_metadata_id", "name"], name: "index_ticket_metadata_options_on_ticket_metadata_id_and_name", unique: true
  end

  create_table "ticket_metadata_values", force: :cascade do |t|
    t.bigint "ticket_metadata_id", null: false
    t.bigint "ticket_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "ticket_metadata_option_id"
    t.index ["ticket_id", "ticket_metadata_id"], name: "index_ticket_metadata_values_on_ticket_and_metadata", unique: true
    t.index ["ticket_metadata_id"], name: "index_ticket_metadata_values_on_ticket_metadata_id"
    t.index ["ticket_metadata_option_id"], name: "index_ticket_metadata_values_on_ticket_metadata_option_id"
  end

  create_table "tickets", force: :cascade do |t|
    t.bigint "project_id"
    t.bigint "creator_id"
    t.bigint "assignee_id"
    t.string "title", null: false
    t.text "description"
    t.date "due_on"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "lock_version", default: 0, null: false
    t.index ["assignee_id"], name: "index_tickets_on_assignee_id"
    t.index ["creator_id"], name: "index_tickets_on_creator_id"
    t.index ["project_id"], name: "index_tickets_on_project_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", default: "", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "confirmation_sent_at", precision: nil
    t.string "unconfirmed_email"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "invitation_token"
    t.datetime "invitation_created_at", precision: nil
    t.datetime "invitation_sent_at", precision: nil
    t.datetime "invitation_accepted_at", precision: nil
    t.integer "invitation_limit"
    t.bigint "invited_by_id"
    t.string "invited_by_type"
    t.boolean "admin"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["invitation_token"], name: "index_users_on_invitation_token", unique: true
    t.index ["invited_by_id", "invited_by_type"], name: "index_users_on_invited_by_id_and_invited_by_type"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "comments", "tickets"
  add_foreign_key "comments", "users"
  add_foreign_key "project_members", "projects"
  add_foreign_key "project_members", "users"
  add_foreign_key "ticket_draft_batches", "projects"
  add_foreign_key "ticket_draft_batches", "users"
  add_foreign_key "ticket_embeddings", "tickets"
  add_foreign_key "ticket_histories", "tickets"
  add_foreign_key "ticket_histories", "users"
  add_foreign_key "ticket_metadata", "projects"
  add_foreign_key "ticket_metadata_options", "ticket_metadata", column: "ticket_metadata_id"
  add_foreign_key "ticket_metadata_values", "ticket_metadata", column: "ticket_metadata_id"
  add_foreign_key "ticket_metadata_values", "ticket_metadata_options"
  add_foreign_key "ticket_metadata_values", "tickets"
  add_foreign_key "tickets", "projects"
  add_foreign_key "tickets", "users", column: "assignee_id"
  add_foreign_key "tickets", "users", column: "creator_id"
end
