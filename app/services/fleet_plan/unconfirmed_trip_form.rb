# Convert to Trip (V5-C2, logic/mixins/plan-pen.js pnPenConvert): the trip form filled with what an unconfirmed trip knows, in the
# shape POST /trips takes. kind (blank never: the column has a default), title, client (the linked one, else a client with exactly
# that name, else `client_name` for the FE to pick or add), start / end, stops [from, to], pax = seats, days (none → Mon–Fri),
# recurring when a Shuttle / School Run / more than one day (else a one-off on the date), the bus, notes, price a month, start date =
# the Plan date. The trip form needs a vehicle type: the bus's type by seats (else by the seats needed), when one fits. Saving the trip with `fleet_plan_unconfirmed_trip_id` deletes the unconfirmed trip (Trips::Save).
#   FleetPlan::UnconfirmedTripForm.call(record:, date:) → Hash
module FleetPlan
  class UnconfirmedTripForm < ApplicationService
    WEEKDAYS = [ 1, 2, 3, 4, 5 ].freeze

    def initialize(record:, date:)
      @record = record
      @date = date
    end

    def call
      p = @record
      client_id = p.client_id || (p.client_name && Client.kept.managed.where.not(kind: "individual").where("lower(name) = ?", p.client_name.downcase).pick(:id))
      days = p.days.presence || WEEKDAYS
      trip = {
        kind: p.kind, title: p.title, client_id:, starts_on: @date, start_time: p.start_time_hm, end_time: p.end_time_hm,
        days: p.recurring? ? days : [], pax: p.seats, notes: p.note, vehicles_count: 1,
        stops_attributes: [ { direction: 1, position: 0, name: p.from_text, use: "pu" }, { direction: 1, position: 1, name: p.to_text, use: "do" } ],
        vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: p.vehicle_id } ],
        vehicle_requirements_attributes: vehicle_type(p).then { it ? [ { vehicle_type_id: it.id, count: 1 } ] : [] }
      }
      trip.merge!(price: p.monthly_price, price_basis: "month") if p.monthly_price.positive?
      { fleet_plan_unconfirmed_trip_id: p.id, client_name: p.client_name, recurring: p.recurring?, trip: }
    end

    private

    # The bus's type (picked, else suggested from its seats); no bus (or no seats) = suggested from the trip's seats.
    def vehicle_type(p)
      types = VehicleTypes::ForVehicle.types
      (p.vehicle && VehicleTypes::ForVehicle.type_of(p.vehicle, types)) || VehicleTypes::ForVehicle.suggest(p.seats, types)
    end
  end
end
