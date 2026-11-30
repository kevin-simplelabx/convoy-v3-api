# Convoy Admin add-on (C1): Corporate Shuttle trips + Staff Access, on unless Convoy switches it off for the company.
class AddCompaniesCorporateShuttleEnabled < ActiveRecord::Migration[8.1]
  def change
    add_column :companies, :corporate_shuttle_enabled, :boolean, null: false, default: true
  end
end
