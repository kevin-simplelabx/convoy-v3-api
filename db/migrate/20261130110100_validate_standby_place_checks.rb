# Second step of AddStandbySame: validate the "a place unless at the first pick-up point" checks.
class ValidateStandbyPlaceChecks < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :trip_standbys, name: "trip_standbys_place"
    validate_check_constraint :booking_trip_standbys, name: "booking_trip_standbys_place"
  end
end
