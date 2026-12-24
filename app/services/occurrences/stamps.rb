# The assignment stamps of a run (V7-R5), worked out from what it had and what it gets:
# - vehicle_assigned_at / _by_id: set when a run with no bus gets one, cleared when it goes back to Unassigned; a bus to another bus keeps them.
# - driver_assigned_at: set when the driver changes to someone, cleared when no driver is left.
# Sync (insert / update) and Move (this date only) call it, so every writer of vehicle / driver stamps the same way.
# before / after: anything answering vehicle_id, driver_id, operator_driver_id, driver_name (a TripOccurrence, a Hash or nil for a new row).
module Occurrences
  module Stamps
    DRIVER_KEYS = %i[driver_id operator_driver_id driver_name].freeze

    # Only the stamp columns that change (empty when nothing does). `by` = the user who did it, nil for Sync.
    def self.for(before, after, now: Time.current, by: nil)
      stamps = {}
      had_bus = read(before, :vehicle_id).present?
      has_bus = read(after, :vehicle_id).present?
      stamps.merge!(vehicle_assigned_at: now, vehicle_assigned_by_id: by&.id) if has_bus && !had_bus
      stamps.merge!(vehicle_assigned_at: nil, vehicle_assigned_by_id: nil) if had_bus && !has_bus

      old_driver = DRIVER_KEYS.map { read(before, it) }
      new_driver = DRIVER_KEYS.map { read(after, it) }
      stamps[:driver_assigned_at] = new_driver.any? ? now : nil if old_driver != new_driver
      stamps
    end

    def self.read(row, key) = row.is_a?(Hash) ? row[key] : row&.public_send(key)
  end
end
