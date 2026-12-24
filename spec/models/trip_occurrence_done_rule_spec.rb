require "rails_helper"

# V7-R3: one "run is over" rule. TripOccurrence::ENDED_SQL (Trips chips, the ended scope) and #ended? (grid, driver pay,
# operator pay, Edit, Ops Control, bus change notices) must agree on every case; the pay predicates build on it.
# Now is Thursday 05/11/2026 10:00.
RSpec.describe TripOccurrence, "#ended?" do
  let(:company) { create(:company) }
  let(:now) { Time.zone.local(2026, 11, 5, 10, 0) }
  let(:vehicle) { within_tenant(company) { create(:vehicle) } }
  let(:trip) { within_tenant(company) { create(:trip, starts_on: now.to_date - 3) } }

  # name => [row, ended?]
  let(:cases) do
    {
      "past its planned end, still scheduled (before the Complete job)" => [ run, true ],
      "ends exactly now" => [ run(starts: now - 1.hour, ends: now), true ],
      "completed by the job" => [ run(status: "completed"), true ],
      "ended early in the Driver app" => [ run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour, ended_at: now - 5.minutes), true ],
      "running" => [ run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour), false ],
      "upcoming" => [ run(starts: now + 1.hour, ends: now + 2.hours), false ],
      "with a bus, not started, past its end but within 2 hours of its start" => [ run(starts: now - 119.minutes, ends: now - 1.hour, vehicle:), false ],
      "with a bus, started, past its end" => [ run(starts: now - 3.hours, ends: now - 1.hour, started_at: now - 3.hours, vehicle:), true ]
    }
  end

  # Missed (V7-A1): over, billed, not paid to the driver.
  let(:missed) do
    {
      "marked by the job" => run(starts: now - 5.hours, ends: now - 4.hours, vehicle:, status: "missed", missed_at: now - 3.hours),
      "due now, before the job" => run(starts: now - 2.hours, ends: now - 1.hour, vehicle:),
      "due now, a long run still in its planned time" => run(starts: now - 2.hours, ends: now + 5.hours, vehicle:)
    }
  end

  def run(date: now.to_date, starts: now - 2.hours, ends: now - 1.hour, **attrs)
    within_tenant(company) do
      described_class.create!(trip:, date:, start_time: (starts.hour * 60) + starts.min, end_time: (ends.hour * 60) + ends.min,
                              starts_at: starts, ends_at: ends, kind: trip.kind, trip_label: trip.decorate.trip_id,
                              slot_no: (@slot = @slot.to_i + 1), run_key: "r#{@slot}", **attrs)
    end
  end

  before { travel_to now }

  it "#ended? and the ended scope (ENDED_SQL) agree" do
    cases.each { |name, (occ, ended)| expect(occ.ended?(now)).to eq(ended), name }
    ids = within_tenant(company) { described_class.ended(now).pluck(:id) }
    expect(ids).to match_array(cases.values.select(&:last).map { it.first.id })
  end

  it "a missed run is over and billed, never paid to the driver; Ruby and MISSED_SQL agree" do
    missed.each do |name, occ|
      expect([ occ.missed_run?(now), occ.ended?(now), occ.billable_done?(now), occ.done_for_pay?(now) ]).to eq([ true, true, true, false ]), name
      expect([ occ.grid_status(now), occ.status_group(now) ]).to eq(%w[missed missed]), name
    end
    cases.each { |name, (occ, _)| expect(occ.missed_run?(now)).to be(false), name }
    within_tenant(company) do
      expect(described_class.where(described_class::MISSED_SQL, now:).pluck(:id)).to match_array(missed.values.map(&:id))
      expect(described_class.ended(now).pluck(:id)).to include(*missed.values.map(&:id))
    end
  end

  it "driver pay counts every ended run that was not cancelled" do
    cases.each { |name, (occ, ended)| expect(occ.done_for_pay?(now)).to eq(ended), name }
    expect(run(status: "cancelled").done_for_pay?(now)).to be(false)
  end

  it "operator pay: an ended run, or a cancelled run once its day has passed" do
    cases.each { |name, (occ, ended)| expect(occ.billable_done?(now)).to eq(ended), name }
    expect(run(status: "cancelled").billable_done?(now)).to be(false)
    yesterday = now - 1.day
    expect(run(date: yesterday.to_date, starts: yesterday - 1.hour, ends: yesterday, status: "cancelled").billable_done?(now)).to be(true)
  end

  it "the grid, the Trips chip and its SQL say the same" do
    occs = cases.values.map(&:first) + missed.values + [ run(status: "cancelled") ]
    sql = described_class.sanitize_sql_array([ RunSearch::STATUS_SQL, { now: } ])
    chips = within_tenant(company) { described_class.where(id: occs.map(&:id)).pluck(:id, Arel.sql(sql)).to_h }
    occs.each do |occ|
      expect(chips[occ.id]).to eq(occ.status_group(now))
      expect(occ.grid_status(now) == "done").to eq(occ.status_group(now) == "completed")
    end
  end
end
