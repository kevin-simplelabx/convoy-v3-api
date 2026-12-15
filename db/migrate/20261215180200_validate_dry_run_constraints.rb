class ValidateDryRunConstraints < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :trips, name: "trips_kind"
    validate_check_constraint :trips, name: "trips_client_unless_dry_run"
    validate_foreign_key :trip_stops, column: :source_stop_id
  end
end
