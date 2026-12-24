require "rails_helper"

# V7-A2: a run that got its bus after its start (or was entered after it) is "Assigned After Start" until someone says it ran.
RSpec.describe "Assigned After Start" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }
  let(:vehicle) { within_tenant(company) { create(:vehicle) } }
  let(:other) { within_tenant(company) { create(:vehicle) } }
  let(:day) { Date.new(2026, 11, 5) }
  let(:nine) { Time.zone.local(2026, 11, 5, 9, 0) }

  before { travel_to Time.zone.local(2026, 11, 5, 6, 0) }

  def make(recurring: false, bus: nil)
    within_tenant(company) do
      attrs = { starts_on: day, start_time: 540, end_time: 585 }
      attrs.merge!(days: (0..6).to_a, end_mode: "date", ends_on: day + 7) if recurring
      trip = create(:trip, **attrs)
      trip.vehicle_slots.create!(slot_no: 1, vehicle: bus) if bus
      Occurrences::Sync.call(trips: [ trip ])
      trip
    end
  end

  def run(trip) = within_tenant(company) { TripOccurrence.find_by!(trip_id: trip.id, date: day) }

  def move(trip, to, scope: "one")
    within_tenant(company) { Occurrences::Move.call(occurrence: run(trip), vehicle: to, scope:, user:) }
    run(trip)
  end

  def complete = within_tenant(company) { Occurrences::Complete.call }

  def chip(occ) = within_tenant(company) do
    RunSearch.new(TripOccurrence.all, ActionController::Parameters.new(from: day.iso8601, to: day.iso8601, status_group: "after")).call.map(&:id).include?(occ.id)
  end

  it "shows a run that gets its first bus after the start, whatever the scope or the trip's repeat" do
    trips = [ make, make(recurring: true), make(recurring: true) ]
    travel_to nine + 1.hour
    complete # no bus: stays unassigned, the clock never completes it (V8-A2)
    expect([ run(trips[0]).status, run(trips[0]).grid_status ]).to eq(%w[scheduled unassigned])

    { trips[0] => "one", trips[1] => "one", trips[2] => "later" }.each do |trip, scope|
      occ = move(trip, vehicle, scope:)
      expect([ occ.vehicle_id, occ.status, occ.completed_via, occ.grid_status, occ.status_group ]).to eq([ vehicle.id, "scheduled", nil, "after", "after" ])
      expect([ occ.assigned_after_start?, chip(occ) ]).to eq([ true, true ])
    end
  end

  it "stays Assigned After Start, not Missed, after the 2 hours" do
    trip = make
    travel_to nine + 4.hours
    complete
    occ = move(trip, vehicle)
    expect([ occ.status, occ.grid_status, occ.done_for_pay? ]).to eq([ "scheduled", "after", false ])
    complete
    expect([ occ.reload.status, occ.grid_status, occ.done_for_pay? ]).to eq([ "missed", "after", false ])
  end

  it "never counts a bus moved to another bus" do
    trip = make(recurring: true, bus: vehicle)
    travel_to nine + 30.minutes
    occ = move(trip, other)
    expect([ occ.vehicle_id, occ.assigned_after_start?, occ.grid_status ]).to eq([ other.id, false, "not_started" ])
  end

  it "covers a trip entered after its start" do
    travel_to nine + 4.hours
    occ = run(make(bus: vehicle))
    complete
    expect([ occ.reload.status, occ.grid_status, occ.assigned_after_start? ]).to eq([ "missed", "after", true ])
  end

  it "gives way to started and completed, and keeps the fact" do
    travel_to nine + 30.minutes
    occ = run(make(bus: vehicle))
    within_tenant(company) { occ.update!(started_at: Time.current) }
    expect([ occ.grid_status, occ.assigned_after_start? ]).to eq([ "live", true ])
    within_tenant(company) { occ.update!(status: "completed", completed_via: "force_end", ended_at: Time.current) }
    expect([ occ.grid_status, occ.status_group, occ.assigned_after_start?, chip(occ) ]).to eq([ "done", "completed", true, false ])
  end

  it "tells the driver only about a run they got after its start, a swap included" do
    driver = within_tenant(company) { create(:driver) }
    travel_to nine + 30.minutes
    occ = run(make(bus: vehicle))
    told = -> { DriverApp::Runs.assigned_after_start?(occ, driver) }
    occ.driver = driver
    occ.driver_assigned_at = Time.current
    expect(told.call).to be(true)
    occ.driver_assigned_at = nine - 1.day
    expect(told.call).to be(false)
  end

  describe "correcting the bus of a run whose start has passed" do
    let(:driver) { within_tenant(company) { create(:driver) } }

    def late(recurring: false)
      trip = make(recurring:, bus: vehicle)
      travel_to nine + 30.minutes
      trip
    end

    [ [ false, "one" ], [ true, "one" ], [ true, "later" ] ].each do |recurring, scope|
      it "changes the run (#{recurring ? 'repeating' : 'one-off'}, #{scope}), to another bus or none" do
        trip = late(recurring:)
        expect(move(trip, other, scope:).vehicle_id).to eq(other.id)
        expect(move(trip, nil, scope:).vehicle_id).to be_nil
        expect(within_tenant(company) { Occurrences::Verify.call }).to be_empty
      end
    end

    it "is refused once the driver pressed Start" do
      trip = late
      within_tenant(company) { run(trip).update!(started_at: Time.current) }
      expect { move(trip, other) }.to raise_error(ApplicationService::Error, /already started/)
      expect(run(trip).vehicle_id).to eq(vehicle.id)
      expect(within_tenant(company) { trip.vehicle_slots.reload.first.vehicle_id }).to eq(vehicle.id)
    end

    it "is refused when the driver's month is confirmed, and writes nothing" do
      within_tenant(company) { vehicle.driver_schedules.create!(driver:, starts_on: day - 30) }
      trip = late
      allow(DriverPayMonth).to receive(:confirmed_for?) { |id, _| id == driver.id }
      expect { move(trip, other) }.to raise_error(ApplicationService::Error, /is confirmed/)
      expect(run(trip).vehicle_id).to eq(vehicle.id)
      expect(within_tenant(company) { trip.vehicle_slots.reload.first.vehicle_id }).to eq(vehicle.id)
    end

    it "sends no bus change notice for a run that is over" do
      trip = late(recurring: true)
      travel_to nine + 1.hour
      expect { move(trip, other) }.not_to change { within_tenant(company) { BusChangeNotice.count } }
    end
  end

  it "shows on Trip History and Ops Control, without alerts" do
    trip = make
    travel_to nine + 4.hours
    complete
    occ = move(trip, vehicle)
    complete
    occ.reload
    within_tenant(company) do
      expect(TripHistory.outcome(occ)).to eq("after")
      expect(TripOccurrence.left_joins(:correction).where(id: occ.id).pick(Arel.sql(TripHistoryQuery::OUTCOME_SQL))).to eq("after")
      check = OpsControl::Check.new(occ, now: Time.current, session: nil, last_seen: nil)
      expect([ check.state, check.hits ]).to eq([ "after", [] ])
    end
  end
end
