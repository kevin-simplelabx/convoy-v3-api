require "rails_helper"

RSpec.describe Occurrences::FixHourlyBudget, :tenant do
  let(:hup) { create(:operator, name: "Hup Seng") }
  let(:bus) { create(:vehicle, plate: "PC7475L", operator: hup) }

  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  def disposal(on)
    create(:trip, kind: :disposal, hourly_rate: true, starts_on: on, start_time: "10:00", hours: 4, operator_cost: 40).tap do |t|
      t.vehicle_slots.create!(slot_no: 1, vehicle: bus)
      Occurrences::Sync.call(trips: [ t ])
    end
  end

  # The old behaviour: the hourly budget stored as the whole run's cost (with the old generator's digest).
  def old_cost!(trip) = TripOccurrence.where(trip:).update_all(operator_cost: 40, source_digest: "old")

  it "sets rate x hours on future runs and started runs not in a batch; keeps batched runs and costs set by hand" do
    past = disposal(Date.new(2026, 10, 28))
    batched = disposal(Date.new(2026, 10, 29))
    by_hand = disposal(Date.new(2026, 10, 30))
    future = disposal(Date.new(2026, 11, 5))
    [ past, batched, by_hand, future ].each { old_cost!(it) }
    TripOccurrence.find_by!(trip: by_hand).update!(operator_cost: 40, overridden_fields: [ "operator_cost" ])
    occ = TripOccurrence.find_by!(trip: batched)
    batch = OperatorPayBatch.create!(number: "OPB-1", pay_date: Date.new(2026, 11, 1))
    batch.batch_operators.create!(operator: hup).lines.create!(ref: "run:#{occ.id}:#{occ.date}", source: "trip", description: "Disposal", amount: 40)

    result = described_class.call
    expect(result).to include(fixed: 1, check: [])
    cost = ->(trip) { TripOccurrence.find_by!(trip:).operator_cost }
    expect([ cost.(past), cost.(batched), cost.(by_hand), cost.(future) ]).to eq([ 160, 40, 40, 160 ])
    expect(described_class.call).to include(fixed: 0)
  end
end
