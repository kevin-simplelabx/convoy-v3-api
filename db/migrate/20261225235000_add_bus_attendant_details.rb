# V8-D1 Bus Attendants: own | managed, email, licence valid until, who a managed one works for (a Managed Operator, or a
# name + office phone typed), usual pick-up / drop-off places (PlaceFields, one note or one each for the driver and the
# attendant) and the link / open events of the file access log. The NRIC switch is a Flipper feature (not a column). Files are `attachments` (roles nric / licence / other; place photos role photo). Safe to run twice.
class AddBusAttendantDetails < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :attendants, :kind, :string, default: "own", null: false, if_not_exists: true
    add_column :attendants, :email, :string, if_not_exists: true
    add_column :attendants, :licence_valid_until, :date, if_not_exists: true
    add_column :attendants, :employer_operator_id, :bigint, if_not_exists: true
    add_column :attendants, :employer_name, :string, if_not_exists: true
    add_column :attendants, :employer_phone, :string, if_not_exists: true
    unless check_constraint_exists?(:attendants, name: "attendants_kind")
      add_check_constraint :attendants, "kind IN ('own', 'managed')", name: "attendants_kind", validate: false
      validate_check_constraint :attendants, name: "attendants_kind"
    end
    unless foreign_key_exists?(:attendants, :operators, column: :employer_operator_id)
      add_foreign_key :attendants, :operators, column: :employer_operator_id, on_delete: :nullify, validate: false
      validate_foreign_key :attendants, :operators, column: :employer_operator_id
    end
    add_index :attendants, :employer_operator_id, where: "employer_operator_id IS NOT NULL", algorithm: :concurrently, if_not_exists: true
    # The list (?kind=) and the mobile check read kept rows of one company.
    add_index :attendants, %i[company_id kind phone], where: "discarded_at IS NULL", name: "index_attendants_kept_on_company_kind_phone",
                                                       algorithm: :concurrently, if_not_exists: true

    create_table :attendant_places, if_not_exists: true do |t|
      t.references :company, null: false, foreign_key: true
      t.references :attendant, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :role, null: false
      t.string :name
      t.text :address
      t.decimal :lat, precision: 10, scale: 7
      t.decimal :lng, precision: 10, scale: 7
      t.string :place_name
      t.decimal :place_lat, precision: 10, scale: 7
      t.decimal :place_lng, precision: 10, scale: 7
      t.text :place_address
      t.boolean :address_by_hand, default: false, null: false
      t.string :street_view_url
      t.text :note
      t.text :attendant_note
      t.boolean :notes_split, default: false, null: false
      t.timestamps
      t.index %i[attendant_id role], unique: true
      t.check_constraint "role IN ('pickup', 'dropoff')", name: "attendant_places_role"
    end

    # Who made a link to a sensitive file (link) and who opened it (open; R7 wrote only these).
    add_column :file_access_logs, :event, :string, default: "open", null: false, if_not_exists: true
  end

  def down
    remove_column :file_access_logs, :event
    drop_table :attendant_places
    remove_index :attendants, name: "index_attendants_kept_on_company_kind_phone", if_exists: true
    remove_foreign_key :attendants, column: :employer_operator_id, if_exists: true
    remove_check_constraint :attendants, name: "attendants_kind", if_exists: true
    %i[kind email licence_valid_until employer_operator_id employer_name employer_phone].each { remove_column :attendants, it }
  end
end
