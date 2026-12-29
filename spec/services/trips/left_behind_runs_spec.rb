require "rails_helper"

RSpec.describe Trips::LeftBehindRuns do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }

  before { travel_to Time.zone.local(2027, 1, 31, 12, 0) }

  around { |example| ActsAsTenant.with_tenant(company) { example.run } }

  def trip(**attrs)
    described = { kind: "ad_hoc", client: create(:client), title: "Airport Run", starts_on: Date.new(2027, 2, 1), days: [], end_mode: "none",
                  start_time: "07:15", end_time: "08:00", price: 200, price_basis: "trip", skip_public_holidays: false,
                  stops_attributes: [ { position: 0, name: "Bishan", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
                  vehicle_requirements_attributes: [ { vehicle_type_id: (VehicleType.find_by(key: "van") || create(:vehicle_type, key: "van")).id, count: 1 } ] }
    Trips::Save.call(trip: Trip.new, attributes: described.merge(attrs), user:).trip
  end

  it "lists the run a moved one-off trip left on its old date, and only that one" do
    moved = trip
    trip
    trip(days: [ 1, 2 ], end_mode: "date", ends_on: Date.new(2027, 2, 28), title: "Office Bus")
    expect(described_class.call).to eq([])

    # As the code before V9-R2 left it: the trip on its new date, the run still on the old one.
    old_run = TripOccurrence.find_by!(trip_id: moved.id)
    moved.update_columns(starts_on: Date.new(2027, 2, 9))
    TripOccurrence.where(id: old_run.id).update_all(status: "completed", started_at: old_run.starts_at)

    row = described_class.call.sole
    expect(row).to have_attributes(trip_id: moved.id, trip_date: Date.new(2027, 2, 9), occurrence_id: old_run.id, date: Date.new(2027, 2, 1),
                                   status: "completed", started: true, invoiced: false, in_driver_pay: false)
    expect(row.to_s).to include("now on 2027-02-09", "on 2027-02-01, completed, started by the driver")

    TripOccurrence.where(id: old_run.id).update_all(status: "removed")
    expect(described_class.call).to eq([])
  end
end
