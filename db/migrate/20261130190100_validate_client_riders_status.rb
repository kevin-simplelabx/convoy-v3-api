class ValidateClientRidersStatus < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :client_riders, name: "client_riders_status"
  end
end
