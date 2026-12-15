# V4-A2: the hours the Scheduler opens on (Company Profile > Operating Hours), minutes after midnight.
# To earlier than From = the window runs past midnight. Not the same as ops_hours (contact hours text for drivers).
class AddCompaniesOperatingHours < ActiveRecord::Migration[8.1]
  def change
    add_column :companies, :operating_from, :integer, default: 300, null: false
    add_column :companies, :operating_to, :integer, default: 1320, null: false
  end
end
