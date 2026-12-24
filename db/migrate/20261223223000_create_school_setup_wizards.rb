# V7-K1: Set Up School Bus. The wizard's progress per school (the answers are a draft snapshot to carry on later; the
# settings themselves go into the Year Setup tables), the school's route rules (what new route plans start from) and
# Hand Over to an Adult on Attendant Rules.
class CreateSchoolSetupWizards < ActiveRecord::Migration[8.1]
  def change
    create_table :school_setup_wizards do |t|
      t.references :company, null: false, foreign_key: true
      t.references :school, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :academic_year, foreign_key: { on_delete: :nullify } # the year the Calendar step set up
      t.integer :step, null: false, default: 1 # the step to open on Continue Setup (7 = the end page)
      t.integer :done_steps, null: false, array: true, default: [] # answered with Next (not skipped)
      t.integer :saved_steps, null: false, array: true, default: [] # written into the Year Setup tables
      t.jsonb :answers, null: false, default: {} # draft answers, only to carry on later
      t.references :started_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :finished_at
      t.datetime :hidden_at
      t.timestamps

      t.check_constraint "step BETWEEN 1 AND 7", name: "school_setup_wizards_step"
    end

    create_table :school_route_rules do |t|
      t.references :company, null: false, foreign_key: true
      t.references :school, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.integer :max_ride_minutes, null: false
      t.integer :free_seats_pct, null: false, default: 0
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps

      t.check_constraint "max_ride_minutes BETWEEN 10 AND 180", name: "school_route_rules_ride"
      t.check_constraint "free_seats_pct BETWEEN 0 AND 50", name: "school_route_rules_free"
    end

    # Small table; a constant default needs no rewrite.
    add_column :school_attendant_policies, :handover_adult, :boolean, null: false, default: false
    add_column :school_attendant_policies, :handover_levels, :string, array: true, null: false, default: []
  end
end
