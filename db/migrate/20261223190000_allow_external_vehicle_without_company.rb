# V7-H1 (R8a): a hired bus whose company is not known yet gets an operator record of its own, named after the plate and
# flagged name_unknown (operators.name stays NOT NULL: about 30 places read it). Those placeholder names are left out of
# the unique name index. The hired driver's Share Form also takes make and model.
class AllowExternalVehicleWithoutCompany < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :operators, :name_unknown, :boolean, null: false, default: false
    add_column :external_vehicle_submissions, :make, :string
    add_column :external_vehicle_submissions, :model, :string
    add_index :operators, %i[company_id kind name], unique: true, where: "discarded_at IS NULL AND NOT name_unknown",
                                                    name: "index_operators_on_company_kind_known_name", algorithm: :concurrently
    remove_index :operators, column: %i[company_id kind name], unique: true, where: "discarded_at IS NULL",
                             name: "index_operators_on_company_id_and_kind_and_name", algorithm: :concurrently
  end
end
