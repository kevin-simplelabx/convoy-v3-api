# V4-F1: companies.depot_lat / depot_lng are both set or both empty (added not validated, so the companies table is not locked).
class ValidateFleetPlanCompanyDepot < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :companies, name: "companies_depot_pin"
  end
end
