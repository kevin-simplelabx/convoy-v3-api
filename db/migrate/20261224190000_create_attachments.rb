# V8-R7: one table for every uploaded file / photo that belongs to a record (Attachment + HasAttachments), and the log of
# who opened a sensitive one (file_access_logs, D1 NRIC files). legacy_key ties a row to the old table row it was copied
# from while the files move (next migration); it is dropped there once the move is verified.
class CreateAttachments < ActiveRecord::Migration[8.1]
  def change
    create_table :attachments do |t|
      t.references :company, null: false, foreign_key: true
      t.string :attachable_type, null: false
      t.bigint :attachable_id, null: false
      t.string :role, null: false
      t.string :file, null: false
      t.string :name
      t.string :content_type
      t.bigint :byte_size
      t.integer :position, null: false, default: 0
      t.string :caption
      t.boolean :sensitive, null: false, default: false
      t.references :uploaded_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: { where: "uploaded_by_id IS NOT NULL" }
      t.references :uploaded_by_client_user, foreign_key: { to_table: :client_users, on_delete: :nullify },
                                             index: { where: "uploaded_by_client_user_id IS NOT NULL" }
      t.string :legacy_key
      t.timestamps
      t.check_constraint "num_nonnulls(uploaded_by_id, uploaded_by_client_user_id) <= 1", name: "attachments_uploaded_by_one"
    end
    add_index :attachments, %i[attachable_type attachable_id role], name: "index_attachments_on_attachable_role"
    add_index :attachments, :legacy_key, unique: true, where: "legacy_key IS NOT NULL"

    # attachment_id is kept (nullified) when the file is removed: the log still says who opened it.
    create_table :file_access_logs do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :attachment, foreign_key: { on_delete: :nullify }
      t.references :user, foreign_key: { on_delete: :nullify }, index: { where: "user_id IS NOT NULL" }
      t.string :version
      t.timestamptz :at, null: false
    end
    add_index :file_access_logs, %i[company_id at]
  end
end
