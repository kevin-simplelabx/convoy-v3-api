# V5-F1: a second note per stop, the one riders and parents see (driver_note stays for the driver). No backfill.
class AddRiderNoteToTripStops < ActiveRecord::Migration[8.1]
  def change
    add_column :trip_stops, :rider_note, :text
  end
end
