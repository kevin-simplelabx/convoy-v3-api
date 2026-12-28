# V9-R1: overlaps of two periods of a rate plan (driver pay) or a rate card (client prices) that someone has looked at.
# signature = the days and times of both when it was checked; when either changes, the overlap is asked again.
class CreateRatePeriodChecks < ActiveRecord::Migration[8.1]
  def change
    create_table :rate_period_checks do |t|
      t.references :company, null: false, foreign_key: true
      t.references :owner, polymorphic: true, null: false, index: false
      t.bigint :used_period_id, null: false
      t.bigint :other_period_id, null: false
      t.string :signature, null: false
      t.references :checked_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :checked_at, null: false
      t.timestamps
    end
    add_index :rate_period_checks, %i[owner_type owner_id used_period_id other_period_id], unique: true, name: "index_rate_period_checks_unique"
  end
end
