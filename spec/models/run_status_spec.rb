require "rails_helper"

# V8-R2: one RunStatus. Ruby (RunStatus#office and the facts) and SQL (OFFICE_SQL, DONE_SQL, ENDED_SQL, MISSED_SQL,
# AFTER_START_SQL) must agree on every case; the grid, the Trips chip, driver pay, operator pay, Live Ops and the Portal read it.
# V8-A2: the status follows the driver, not the clock (no clock completion, Not Started, School Bus routes wait for the driver).
# Now is Thursday 05/11/2026 10:00.
RSpec.describe RunStatus do
  let(:company) { create(:company) }
  let(:now) { Time.zone.local(2026, 11, 5, 10, 0) }
  let(:vehicle) { within_tenant(company) { create(:vehicle) } }
  let(:trip) { within_tenant(company) { create(:trip, starts_on: now.to_date - 3) } }
  let(:route) do
    within_tenant(company) do
      school = School.create!(name: "Tampines Primary School", short_name: "TPS", client: trip.client || create(:client))
      plan = SchoolPlan.create!(school:, name: "AM Plan", session: "am", effective_from: now.to_date - 3)
      SchoolRoute.create!(plan:, number: 1, label: "R1", start_time: 390, end_time: 435)
    end
  end

  # name => [row, office, ended?, missed?, after?, billable_done?]
  let(:cases) do
    {
      "past its planned end, no bus: stays unassigned" => [ run, "unassigned", false, false, false, true ],
      "no bus, ends exactly now" => [ run(starts: now - 1.hour, ends: now), "unassigned", false, false, false, true ],
      "completed by the clock before V8-A2 (auto)" => [ run(status: "completed", completed_via: "auto"), "completed", true, false, false, true ],
      "ended early in the Driver app" => [ run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour, ended_at: now - 5.minutes, vehicle:), "completed", true, false, false, true ],
      "running, no bus" => [ run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour), "unassigned", false, false, false, false ],
      "running with a bus" => [ run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour, vehicle:), "live", false, false, false, false ],
      "start passed, bus, not started yet" => [ run(starts: now - 10.minutes, ends: now + 1.hour, vehicle:), "not_started", false, false, false, false ],
      "upcoming, no bus" => [ run(starts: now + 1.hour, ends: now + 2.hours), "unassigned", false, false, false, false ],
      "upcoming with a bus" => [ run(starts: now + 1.hour, ends: now + 2.hours, vehicle:), "assigned", false, false, false, false ],
      "bus, not started, past its end but within 2 hours of its start" => [ run(starts: now - 119.minutes, ends: now - 1.hour, vehicle:), "not_started", false, false, false, false ],
      "bus, started, past its end: still on the road" => [ run(starts: now - 3.hours, ends: now - 1.hour, started_at: now - 3.hours, vehicle:), "live", false, false, false, true ],
      "missed, marked by the job" => [ run(starts: now - 5.hours, ends: now - 4.hours, vehicle:, status: "missed"), "missed", true, true, false, true ],
      "missed, due now, before the job" => [ run(starts: now - 2.hours, ends: now - 1.hour, vehicle:), "missed", true, true, false, true ],
      "missed, a long run still in its planned time" => [ run(starts: now - 2.hours, ends: now + 5.hours, vehicle:), "missed", true, true, false, true ],
      "assigned after start, not missed yet" => [ run(starts: now - 1.hour, ends: now + 1.hour, vehicle:, vehicle_assigned_at: now - 30.minutes), "after", false, false, true, false ],
      "assigned after start, past the missed time" => [ run(starts: now - 3.hours, ends: now - 2.hours, vehicle:, vehicle_assigned_at: now - 150.minutes), "after", true, true, true, true ],
      "assigned after start, marked done by the office" => [ run(starts: now - 3.hours, ends: now - 2.hours, vehicle:, vehicle_assigned_at: now - 150.minutes, status: "completed", completed_via: "office", ended_at: now - 1.hour), "completed", true, false, false, true ],
      "School Bus route, bus, start passed" => [ run(trip: nil, starts: now - 10.minutes, ends: now + 30.minutes, vehicle:), "not_started", false, false, false, false ],
      "School Bus route, bus, never started in 2 hours" => [ run(trip: nil, starts: now - 2.hours, ends: now - 1.hour, vehicle:), "missed", true, true, false, true ],
      "School Bus route, bus assigned after its start: no Assigned After Start" => [ run(trip: nil, starts: now - 10.minutes, ends: now + 30.minutes, vehicle:, vehicle_assigned_at: now - 5.minutes), "not_started", false, false, false, false ],
      "cancelled with a bus" => [ run(vehicle:, status: "cancelled"), "cancelled", false, false, false, false ],
      "cancelled, no bus" => [ run(status: "cancelled", starts: now + 1.hour, ends: now + 2.hours), "cancelled", false, false, false, false ]
    }
  end

  # trip: nil = a School Bus route run.
  def run(trip: self.trip, date: now.to_date, starts: now - 2.hours, ends: now - 1.hour, **attrs)
    within_tenant(company) do
      TripOccurrence.create!(trip:, date:, start_time: (starts.hour * 60) + starts.min, end_time: (ends.hour * 60) + ends.min,
                             starts_at: starts, ends_at: ends, kind: trip&.kind || "school_route", trip_label: trip&.decorate&.trip_id || "R1",
                             school_route: (route unless trip),
                             slot_no: (@slot = @slot.to_i + 1), run_key: "r#{@slot}", **attrs)
    end
  end

  def sql_ids(sql) = within_tenant(company) { TripOccurrence.where(sql, now:).pluck(:id) }
  def expected_ids(index) = cases.values.select { it[index] }.map { it.first.id }

  before { travel_to now }

  it "gives every office status in this order, the same in Ruby and in SQL" do
    sql = TripOccurrence.sanitize_sql_array([ described_class::OFFICE_SQL, { now: } ])
    chips = within_tenant(company) { TripOccurrence.where(id: cases.values.map { it.first.id }).pluck(:id, Arel.sql(sql)).to_h }
    cases.each do |name, (occ, office)|
      expect(described_class.new(occ, now).office).to eq(office), name
      expect(chips[occ.id]).to eq(office), "#{name} (SQL)"
    end
    expect(cases.values.map(&:second).uniq).to match_array(described_class::OFFICE)
  end

  it "the facts agree with their SQL: done, ended, missed, assigned after start" do
    cases.each do |name, (occ, _, ended, missed, after)|
      expect([ occ.ended?(now), occ.missed_run?(now), occ.after_start? ]).to eq([ ended, missed, after ]), name unless occ.cancelled?
    end
    uncancelled = cases.values.reject { it.first.cancelled? }.map { it.first.id }
    expect(sql_ids(described_class::ENDED_SQL) & uncancelled).to match_array(expected_ids(2))
    expect(sql_ids(described_class::MISSED_SQL)).to match_array(expected_ids(3))
    expect(sql_ids(described_class::AFTER_START_SQL)).to match_array(expected_ids(4))
    done = cases.values.select { it.second == "completed" }.map { it.first.id }
    expect(sql_ids(described_class::DONE_SQL) & uncancelled).to match_array(done)
  end

  it "the grid and driver pay read the office status; operator pay still counts by the clock (V8-A2 Q4)" do
    cases.each do |name, (occ, office, *, billable)|
      s = described_class.new(occ, now)
      expect(s.grid).to eq({ "completed" => "done", "cancelled" => occ.vehicle_id ? "cancel" : "cancel_unassigned", "assigned" => "ok" }.fetch(office, office)), name
      expect(occ.done_for_pay?(now)).to eq(office == "completed"), name
      expect(occ.billable_done?(now)).to eq(billable), name
    end
    pay = cases.transform_values { |(occ, _)| described_class.new(occ, now).pay }
    expect(pay.values_at("running with a bus", "start passed, bus, not started yet", "bus, started, past its end: still on the road",
                         "upcoming with a bus", "upcoming, no bus", "past its planned end, no bus: stays unassigned"))
      .to eq(%w[running not_started running upcoming upcoming upcoming])
    within_tenant(company) { cases["completed by the clock before V8-A2 (auto)"].first.update!(issue_raised_at: now) }
    expect(described_class.new(cases["completed by the clock before V8-A2 (auto)"].first, now).pay).to eq("issue")
    yesterday = now - 1.day
    expect(run(date: yesterday.to_date, starts: yesterday - 1.hour, ends: yesterday, status: "cancelled").billable_done?(now)).to be(true)
  end

  it "Live Ops and the Portal say where the run is on the road, from the driver's taps" do
    {
      run(starts: now + 2.hours, ends: now + 3.hours, vehicle:) => %w[scheduled scheduled],
      run(starts: now + 20.minutes, ends: now + 2.hours, vehicle:) => %w[on_the_way scheduled],
      run(starts: now - 10.minutes, ends: now + 1.hour, vehicle:) => %w[not_started scheduled],
      run(starts: now - 10.minutes, ends: now + 1.hour, vehicle:, started_at: now - 15.minutes) => %w[running on_the_way],
      run(starts: now - 3.hours, ends: now - 1.hour, vehicle:, started_at: now - 3.hours) => %w[running on_the_way],
      run(starts: now - 2.hours, ends: now - 1.hour) => %w[not_started scheduled],
      run(starts: now - 2.hours, ends: now - 1.hour, vehicle:) => %w[missed missed],
      run(starts: now - 2.hours, ends: now - 1.hour, vehicle:, started_at: now - 2.hours, ended_at: now - 1.hour) => %w[ended ended],
      run(vehicle:, status: "cancelled") => %w[cancelled ended],
      run(vehicle:, status: "skipped") => %w[cancelled ended]
    }.each do |occ, (live, portal)|
      states = within_tenant(company) { [ occ.run_status(now).live_view, Portal::RunState.call(occ, now) ] }
      expect(states).to eq([ live, portal ]), occ.slot_no.to_s
    end
  end
end
