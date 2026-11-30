# Convoy App Work tab (A5): how an account was created (the Request Access card is only for accounts made on the Work tab)
# and the Request Access asks: one row per transport company with a client on the work email's domain (R9), or one row
# routed to Convoy as a Company Lead when none has. company_leads gets the person's message.
class CreateAccessRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :app_accounts, :joined_via, :string
    add_check_constraint :app_accounts, "joined_via IN ('mobile', 'email', 'work')", name: "app_accounts_joined_via", validate: false

    add_column :company_leads, :message, :text

    create_table :access_requests do |t|
      t.references :app_account, null: false, foreign_key: { on_delete: :cascade }
      t.string :email, null: false
      t.string :domain, null: false
      t.string :company_name, null: false
      t.text :message
      t.string :name
      t.references :company, foreign_key: true, index: false
      t.references :client, foreign_key: true
      t.references :company_lead, foreign_key: true
      t.timestamps

      t.index %i[company_id created_at]
      t.check_constraint "company_id IS NOT NULL OR company_lead_id IS NOT NULL", name: "access_requests_routed"
    end
  end
end
