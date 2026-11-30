# Convoy App child mode (WIP D3a): the child's own notifications (bus near / at the stop, late, change today, coming up,
# school notices). Belong to the child, not the phone; the API shows 7 days and the 03:00 job deletes older rows.
# occurrence_id + occurrence_date point at the run (partitioned table: no FK).
class CreateChildNotifications < ActiveRecord::Migration[8.1]
  def change
    create_table :child_notifications do |t|
      t.references :dependant, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :company, foreign_key: { on_delete: :cascade }
      t.references :notice, foreign_key: { on_delete: :nullify }
      t.bigint :occurrence_id
      t.date :occurrence_date
      t.string :kind, null: false
      t.string :title, null: false
      t.string :body, null: false
      t.string :target
      t.string :dedupe_key, null: false
      t.datetime :read_at
      t.datetime :pushed_at
      t.timestamps
    end
    add_index :child_notifications, %i[dependant_id dedupe_key], unique: true
    add_index :child_notifications, %i[dependant_id created_at]
    add_index :child_notifications, :created_at
    add_check_constraint :child_notifications, "kind IN ('near', 'at_stop', 'late', 'change_today', 'coming_up', 'notice')",
                         name: "child_notifications_kind"
    add_check_constraint :child_notifications, "target IS NULL OR target IN ('watch_live', 'home', 'stops')", name: "child_notifications_target"
  end
end
