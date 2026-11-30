# Convoy App › Contact › Report an Issue (D1, R22): a parent's report about a child's school bus, sent to the company that
# runs it. Code IS-0001 per company; one optional photo (CarrierWave). Saved only: no Convoy OS screen yet (backlog).
class CreateAppIssueReports < ActiveRecord::Migration[8.1]
  def change
    create_table :app_issue_reports do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :school, foreign_key: { on_delete: :nullify }
      t.references :household, foreign_key: { on_delete: :nullify }
      t.references :dependant, foreign_key: { on_delete: :nullify }
      t.references :app_account, foreign_key: { on_delete: :nullify }
      t.string :code, null: false
      t.string :rid
      t.string :child_name, null: false
      t.string :trip, null: false
      t.string :category, null: false
      t.text :details, null: false
      t.string :photo
      t.string :reported_by_name, null: false
      t.timestamps
    end
    add_index :app_issue_reports, %i[company_id code], unique: true
    add_index :app_issue_reports, %i[company_id created_at]
    add_check_constraint :app_issue_reports, "trip IN ('am', 'pm', 'other')", name: "app_issue_reports_trip"
    add_check_constraint :app_issue_reports,
                         "category IN ('late', 'no_show', 'missed_stop', 'conduct', 'safety', 'lost_item', 'other')", name: "app_issue_reports_category"
  end
end
