class AddPositionsToOccurrencePassengers < ActiveRecord::Migration[8.1]
  def change
    add_column :occurrence_passengers, :board_position, :integer
    add_column :occurrence_passengers, :alight_position, :integer
  end
end
