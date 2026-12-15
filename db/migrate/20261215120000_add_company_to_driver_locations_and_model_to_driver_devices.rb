# V4-A4: Live Map lists drivers on shift with no vehicle. driver_locations is one row per person, so it now says which
# company the position was reported under (the membership picked on the phone); rows already there stay null (shown nowhere)
# until the next report. driver_devices.model = the phone model ("iPhone 15"), sent by the app.
class AddCompanyToDriverLocationsAndModelToDriverDevices < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :driver_locations, :company_id, :bigint
    add_index :driver_locations, :company_id, algorithm: :concurrently
    add_foreign_key :driver_locations, :companies, column: :company_id, on_delete: :nullify, validate: false
    add_column :driver_devices, :model, :string
  end
end
