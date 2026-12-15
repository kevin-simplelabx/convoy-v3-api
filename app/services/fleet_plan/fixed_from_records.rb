# A bus's fixed costs a month from its own records (Vehicle Financials, cash basis, the same lines): instalment, parking and washing
# = the last 3 full months / 3; insurance and road tax = the last 12 months / 12. A line with nothing recorded is absent (Plan then
# uses the standard). A rented bus has the rental price as its instalment (no Loan Instalments lines exist for it). Lines that
# Vehicle Financials does not keep (LTA inspection, GPS) are never here.
#   FleetPlan::FixedFromRecords.call(vehicle:, today:)   → { "instalment" => BigDecimal, ... }
#   FleetPlan::FixedFromRecords.many(vehicles, today:)   → { vehicle_id => { line => amount } }, one Finance::VehiclePl run for all
module FleetPlan
  class FixedFromRecords < ApplicationService
    STEPS = %i[entries insurance purchase].freeze

    def self.many(vehicles, today: Date.current) = new(vehicle: nil, today:, vehicles:).call_many

    def initialize(vehicle:, today: Date.current, vehicles: nil)
      @vehicles = vehicles || [ vehicle ]
      @today = today
    end

    def call = call_many.values.first

    def call_many
      last = @today.beginning_of_month.prev_month
      pl = Finance::VehiclePl.call(vehicles: @vehicles, from: last << 11, to: last, basis: "cash", today: @today, only: STEPS)
      rentals = VehicleRental.where(vehicle_id: @vehicles.map(&:id)).index_by(&:vehicle_id)
      @vehicles.to_h { |v| [ v.id, lines(v, pl[v.id], rentals[v.id], last) ] }
    end

    private

    def lines(vehicle, months, rental, last)
      out = LINES.select { |_, meta| meta[:records] }.to_h do |line, meta|
        window = (0...meta[:window]).map { last << it }
        total = window.sum { |m| (months[m] || []).select { it[:category] == meta[:category] }.sum { it[:amount] } }
        [ line, (total / meta[:window]).round(2) ]
      end
      out["instalment"] = rental.monthly_price if rental && rental.starts_on <= @today && (rental.ends_on.nil? || rental.ends_on >= @today)
      out.select { |_, amount| amount.positive? }
    end
  end
end
