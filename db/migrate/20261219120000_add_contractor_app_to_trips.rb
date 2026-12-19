# V5-F2 (Q15b): the main contractor's own app typed on the trip (prototype `mcAppC`), used instead of a listed Partner App.
class AddContractorAppToTrips < ActiveRecord::Migration[8.1]
  def change
    add_column :trips, :contractor_app_name, :string
    add_column :trips, :contractor_app_android, :string
    add_column :trips, :contractor_app_ios, :string
  end
end
