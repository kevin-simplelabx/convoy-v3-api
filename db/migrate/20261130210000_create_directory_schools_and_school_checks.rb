# C6 + C7: Convoy's school directory (platform, no country: the list every parent searches when adding a child) and
# Schools to Check (names parents typed that are not on it, one row per tidied name, with every ask under it).
class CreateDirectorySchoolsAndSchoolChecks < ActiveRecord::Migration[8.1]
  def change
    create_table :directory_schools do |t|
      t.string :name, null: false
      # Tidied name (lower case, no dots / apostrophes, single spaces, final " school" dropped): one row per school.
      t.string :name_key, null: false
      t.string :other_names, array: true, default: [], null: false
      # " word word …" of the name and other names, for the word-start search (LIKE '% tok%').
      t.text :search_text, null: false
      t.string :source, null: false
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :discarded_at
      t.timestamps

      t.check_constraint "source IN ('seed', 'company', 'school_check', 'admin')", name: "directory_schools_source"
      t.index :name_key, unique: true
      t.index :name, where: "discarded_at IS NULL", name: "index_directory_schools_kept_on_name"
    end

    create_table :school_checks do |t|
      t.string :key, null: false
      t.string :name, null: false
      t.string :status, null: false, default: "to_check"
      t.references :directory_school, foreign_key: { on_delete: :nullify }
      t.text :note
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :decided_at
      t.integer :asks_count, null: false, default: 0
      t.datetime :last_asked_at
      t.timestamps

      t.check_constraint "status IN ('to_check', 'added', 'same', 'not_school')", name: "school_checks_status"
      t.index :key, unique: true
      t.index %i[status asks_count last_asked_at], order: { asks_count: :desc, last_asked_at: :desc }
    end

    create_table :school_check_asks do |t|
      t.references :school_check, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :name, null: false
      t.references :app_account, foreign_key: { on_delete: :nullify }
      t.references :household, foreign_key: { on_delete: :nullify }
      t.references :dependant, foreign_key: { on_delete: :nullify }
      t.string :source, null: false, default: "Convoy app"
      t.datetime :created_at, null: false

      # One ask per child and name (editing the child again does not count twice).
      t.index %i[school_check_id dependant_id], unique: true
      t.index %i[school_check_id created_at]
    end
  end
end
