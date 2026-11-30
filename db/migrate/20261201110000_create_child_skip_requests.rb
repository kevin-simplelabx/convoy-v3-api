# Convoy App child mode (WIP D3b): Ask My Parent. A signed-in child asks, in the morning, not to take today's afternoon bus;
# the parents get an alert (the 20:00 cut-off stays: they call the bus attendant). A Bus Not Required entry covering that
# afternoon answers it (answered_at + the entry; the child gets "said OK"). One request per child, day and session.
class CreateChildSkipRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :child_skip_requests do |t|
      t.references :dependant, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :company, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :school, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :rid, null: false
      t.date :date, null: false
      t.string :session, null: false, default: "pm"
      t.string :reason, null: false
      t.references :school_rider_absence, foreign_key: { on_delete: :nullify }, index: false
      t.datetime :answered_at
      t.timestamps
    end
    add_index :child_skip_requests, %i[dependant_id date session], unique: true
    add_index :child_skip_requests, %i[school_id rid date]
    add_check_constraint :child_skip_requests, "session IN ('pm')", name: "child_skip_requests_session"
    add_check_constraint :child_skip_requests, "reason IN ('family', 'activity', 'unwell', 'other')", name: "child_skip_requests_reason"
  end
end
