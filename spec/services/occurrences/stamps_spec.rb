require "rails_helper"

# V7-R5: vehicle_assigned_at / _by_id and driver_assigned_at on runs, kept by Sync, set by Move (this date only).
RSpec.describe Occurrences::Stamps, :tenant do
  let(:bus) { create(:vehicle, plate: "ST1A") }
  let(:other_bus) { create(:vehicle, plate: "ST2B") }
  let(:driver) { create(:driver, name: "Eric") }
  let(:user) { create(:user, company: ActsAsTenant.current_tenant) }
  let(:now) { Time.zone.local(2026, 11, 2, 10, 0) } # Monday

  before { travel_to now }

  describe ".for" do
    it "stamps a bus put on a run with none, clears it on Unassigned, and leaves bus to bus alone" do
      expect(described_class.for({ vehicle_id: nil }, { vehicle_id: 1 }, now:, by: user))
        .to eq(vehicle_assigned_at: now, vehicle_assigned_by_id: user.id)
      expect(described_class.for({ vehicle_id: 1 }, { vehicle_id: 2 }, now:)).to eq({})
      expect(described_class.for({ vehicle_id: 1 }, { vehicle_id: nil }, now:)).to eq(vehicle_assigned_at: nil, vehicle_assigned_by_id: nil)
    end

    it "stamps a changed driver (own, operator or by name) and clears it when none is left" do
      expect(described_class.for({ driver_id: 1 }, { driver_id: 2 }, now:)).to eq(driver_assigned_at: now)
      expect(described_class.for({}, { driver_name: "Ali" }, now:)).to eq(driver_assigned_at: now)
      expect(described_class.for({ operator_driver_id: 3 }, {}, now:)).to eq(driver_assigned_at: nil)
      expect(described_class.for({ driver_id: 1 }, { driver_id: 1 }, now:)).to eq({})
    end
  end

  def weekday_trip(**attrs)
    create(:trip, :weekdays, starts_on: Date.new(2026, 10, 26), start_time: "08:00", end_time: "09:00", price: 100, **attrs)
  end

  def run_on(trip, date) = TripOccurrence.find_by!(trip:, date:)

  it "Sync stamps new rows with a bus and driver, and a re-sync keeps the stamps" do
    bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 10, 1))
    trip = weekday_trip
    trip.vehicle_slots.create!(slot_no: 1, vehicle: bus)
    Occurrences::Sync.call(trips: [ trip ])
    occ = run_on(trip, Date.new(2026, 11, 4))
    expect(occ).to have_attributes(vehicle_assigned_at: now, vehicle_assigned_by_id: nil, driver_assigned_at: now)

    travel_to now + 1.day
    trip.update!(price: 150)
    Occurrences::Sync.call(trips: [ trip ])
    expect(occ.reload).to have_attributes(price: 150, vehicle_assigned_at: now, driver_assigned_at: now)
  end

  it "Sync stamps a future run that gets its bus later, and a new driver" do
    trip = weekday_trip
    Occurrences::Sync.call(trips: [ trip ])
    occ = run_on(trip, Date.new(2026, 11, 3))
    expect(occ).to have_attributes(vehicle_id: nil, vehicle_assigned_at: nil, driver_assigned_at: nil)

    travel_to now + 1.hour
    trip.vehicle_slots.create!(slot_no: 1, vehicle: bus)
    bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 10, 1))
    Occurrences::Sync.call(trips: [ trip ])
    expect(occ.reload).to have_attributes(vehicle_id: bus.id, vehicle_assigned_at: now + 1.hour, driver_assigned_at: now + 1.hour)
  end

  it "a trip made after its runs started has its past runs stamped after their start (Assigned After Start)" do
    trip = weekday_trip
    trip.vehicle_slots.create!(slot_no: 1, vehicle: bus)
    Occurrences::Sync.call(trips: [ trip ])
    past = run_on(trip, Date.new(2026, 10, 30))
    expect(past.vehicle_assigned_at).to be > past.starts_at
  end

  it "Move (this date only) on a started run with no bus stamps who and when; bus to bus keeps it" do
    trip = weekday_trip
    Occurrences::Sync.call(trips: [ trip ])
    travel_to Time.zone.local(2026, 11, 3, 9, 0)
    occ = run_on(trip, Date.new(2026, 11, 3))
    expect(occ.starts_at).to be < Time.current

    Occurrences::Move.call(occurrence: occ, vehicle: bus, scope: "one", user:, notice: "dont_send")
    stamped = occ.reload
    expect(stamped).to have_attributes(vehicle_id: bus.id, vehicle_assigned_at: Time.current, vehicle_assigned_by_id: user.id)

    travel_to Time.current + 5.minutes
    Occurrences::Move.call(occurrence: occ.reload, vehicle: other_bus, scope: "one", user:, notice: "dont_send")
    expect(occ.reload).to have_attributes(vehicle_id: other_bus.id, vehicle_assigned_at: stamped.vehicle_assigned_at)
  end
end
