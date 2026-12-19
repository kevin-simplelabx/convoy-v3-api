# Plan Unconfirmed Trips (V5-C2): every company user reads and writes them (as Plan drafts); a Convoy Admin reads only.
class FleetPlanUnconfirmedTripPolicy < ApplicationPolicy
  PERMITTED = [ :title, :client_name, :client_id, :kind, :start_time, :end_time, :from_text, :to_text, :seats, :monthly_price, :vehicle_id,
                :note, :lock_version, { days: [] } ].freeze

  def trip_form? = write?

  def permitted_attributes = PERMITTED
end
