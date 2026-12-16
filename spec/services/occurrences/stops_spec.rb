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
end
