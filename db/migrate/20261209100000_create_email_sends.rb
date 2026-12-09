# Emails sent by a daily job (E13b overdue reminders, E13c statements): one row per
# email, so a job that runs again never sends the same one twice.
class CreateEmailSends < ActiveRecord::Migration[8.1]
  def change
    create_table :email_sends do |t|
      t.references :company, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :record_type, null: false
      t.bigint :record_id, null: false
      t.string :key, null: false, default: ""
      t.string :to, null: false
      t.timestamps
    end
    add_index :email_sends, %i[kind record_type record_id key], unique: true, name: "index_email_sends_once"
  end
end
