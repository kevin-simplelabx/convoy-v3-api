require "rails_helper"

RSpec.describe Occurrences::Stops, :tenant do
  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  it "puts an ad hoc stop time past midnight on the next day" do
    trip = build(:trip, starts_on: Date.new(2026, 11, 3), start_time: "23:40", end_time: "00:50")
    trip.stops = []
    trip.stops.build(position: 0, name: "Changi Airport T3", use: "pu", scheduled_time: "23:40")
    trip.stops.build(position: 1, name: "Orchard Hotel", use: "both", scheduled_time: "00:20")
    trip.stops.build(position: 2, name: "Marina Bay Sands", use: "do", scheduled_time: "00:50")
    trip.save!
    Occurrences::Sync.call(trips: [ trip ])

    occ = TripOccurrence.find_by!(trip:)
    expect(described_class.planned(occ).pluck(:planned_minute)).to eq([ 1420, 1460, 1490 ])
    expect(described_class.planned(occ).pluck(:planned_time)).to eq(%w[23:40 00:20 00:50])
  end

  # Every Run From, a calendar Changed Times day and This Date Only all move every stop with the run (as the Scheduler card).
  it "moves the stop times by the run's whole shift on its date" do
    calendar = create(:calendar, kind: :general)
    user = create(:user, :admin, company: ActsAsTenant.current_tenant)
    trip = build(:trip, :weekdays, starts_on: Date.new(2026, 11, 2), start_time: "08:00", end_time: "09:00", calendar:)
    trip.stops = []
    trip.stops.build(position: 0, name: "Jurong East", use: "pu", scheduled_time: "08:00")
    trip.stops.build(position: 1, name: "Clementi", use: "both", scheduled_time: "08:20")
    trip.stops.build(position: 2, name: "MBC", use: "do", scheduled_time: "09:00")
    trip.save!
    moved = Trip.includes(*Trip::FULL_INCLUDES).find(trip.id) # Every Run From (Occurrences::Edit#move_from_here!)
    Trips::SaveFrom.call(trip: moved, from: Date.new(2026, 11, 4), user: user, attributes: Trips::MoveTime.attributes(moved, 30))
    calendar.days.create!(kind: "shift", starts_on: Date.new(2026, 11, 5), shift_minutes: 60)
    Occurrences::Sync.call(trips: [ trip.reload ])
    times = ->(date) { described_class.planned(TripOccurrence.find_by!(trip:, date:)).pluck(:planned_time) }

    expect(times.(Date.new(2026, 11, 3))).to eq(%w[08:00 08:20 09:00])
    expect(times.(Date.new(2026, 11, 4))).to eq(%w[08:30 08:50 09:30]) # Every Run From +30
    expect(times.(Date.new(2026, 11, 5))).to eq(%w[09:30 09:50 10:30]) # + Changed Times +60
    Occurrences::Edit.new(TripOccurrence.find_by!(trip:, date: Date.new(2026, 11, 3)), user).shift_today!("07:45")
    expect(times.(Date.new(2026, 11, 3))).to eq(%w[07:45 08:05 08:45]) # This Date Only -15
  end
end
