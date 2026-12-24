require "rails_helper"

# V7-A1: a Scheduler run with a bus nobody started within 120 minutes of its (current) start becomes Missed; V8-A2: School Bus
# routes too, and the clock never completes a run.
RSpec.describe "Missed runs" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }
  let(:vehicle) { within_tenant(company) { create(:vehicle) } }
  let(:trip) { within_tenant(company) { create(:trip, starts_on: day) } }
  let(:day) { Date.new(2026, 11, 5) }
  let(:nine) { Time.zone.local(2026, 11, 5, 9, 0) }

  def run(starts: nine, minutes: 45, **attrs)
    from = (starts.hour * 60) + starts.min
    within_tenant(company) do
      TripOccurrence.create!({ trip:, vehicle:, date: day, start_time: from, end_time: from + minutes, starts_at: starts, ends_at: starts + minutes.minutes,
                               kind: trip.kind, trip_label: trip.decorate.trip_id, slot_no: (@slot = @slot.to_i + 1), run_key: "r#{@slot}" }.merge(attrs))
    end
  end

  def complete = within_tenant(company) { Occurrences::Complete.call }

  before { travel_to Time.zone.local(2026, 11, 5, 6, 0) }

  it "marks it at 120 minutes, not at 119 and not at its planned end" do
    occ = run
    travel_to nine + 119.minutes
    expect(complete).to eq(0)
    expect([ occ.reload.status, occ.grid_status ]).to eq(%w[scheduled not_started])

    travel_to nine + 120.minutes
    expect(complete).to eq(1)
    expect(occ.reload).to have_attributes(status: "missed", missed_at: nine + 120.minutes, completed_via: nil, lock_version: 0)
    expect(complete).to eq(0)
  end

  it "never completes a started run or a run with no bus by the clock, and leaves cancelled runs alone (V8-A2)" do
    started = run(started_at: nine)
    open = run(vehicle: nil)
    cancelled = run(status: "cancelled", cancelled_at: nine)
    travel_to nine + 3.hours
    complete
    expect([ started, open, cancelled ].map { it.reload.status }).to eq(%w[scheduled scheduled cancelled])
    expect([ started, open, cancelled ].map(&:grid_status)).to eq(%w[live unassigned cancel])
  end

  it "waits for the driver on a School Bus route too: Not Started, then Missed (V8-A2 Q3)" do
    route = run
    route.trip_id = nil # a School Bus run has no trip
    expect([ route.awaiting_start?, route.ended?(nine + 46.minutes), route.missed_run?(nine + 3.hours) ]).to eq([ true, false, true ])
    expect([ route.status_group(nine + 46.minutes), route.status_group(nine + 3.hours) ]).to eq(%w[not_started missed])
  end

  it "counts from the new start when the office moves it" do
    occ = run
    within_tenant(company) { occ.update!(starts_at: nine + 1.hour, ends_at: nine + 105.minutes, start_time: 600, end_time: 645) }
    travel_to nine + 179.minutes
    expect(complete).to eq(0)
    travel_to nine + 180.minutes
    complete
    expect(occ.reload).to have_attributes(status: "missed", missed_at: nine + 3.hours)
  end

  it "follows the clock when a cancelled run is restored: scheduled within 2 hours, else missed" do
    occ = run(status: "cancelled", cancelled_at: nine)
    restore = -> { within_tenant(company) { Occurrences::Edit.new(occ.reload, user).restore! } }
    travel_to nine + 1.hour
    restore.call
    expect(occ.reload.status).to eq("scheduled")
    within_tenant(company) { Occurrences::Edit.new(occ, user).cancel! }
    travel_to nine + 4.hours
    restore.call
    expect(occ.reload).to have_attributes(status: "missed", missed_at: nine + 2.hours)
    within_tenant(company) { Occurrences::Edit.new(occ, user).cancel! }
    expect(occ.reload).to have_attributes(status: "cancelled", missed_at: nil)
  end

  it "is not force ended by the office, and is a run with no bus again when its bus is taken off" do
    recurring = within_tenant(company) { create(:trip, starts_on: day - 7, days: [ 1, 2, 3, 4, 5 ], end_mode: "never") }
    occ = run(trip: recurring)
    travel_to nine + 3.hours
    complete
    within_tenant(company) do
      expect { Occurrences::Edit.new(occ.reload, user).force_end! }.to raise_error(ApplicationService::Error, /was missed/)
      Occurrences::Move.call(occurrence: occ.reload, vehicle: nil, scope: "one", user:)
    end
    expect(occ.reload).to have_attributes(status: "scheduled", missed_at: nil, vehicle_id: nil)
    expect(occ.grid_status).to eq("unassigned")
  end

  it "shows as Missed in the Client Portal / Convoy App state and in Trip History, and no longer on the Live Map" do
    occ = run(minutes: 600)
    travel_to nine + 3.hours
    complete
    occ.reload
    expect(Portal::RunState.call(occ)).to eq("missed")
    expect(LiveMap.run_now([ occ ], Time.current)).to be_nil
    expect(TripHistory.outcome(occ)).to eq("missed")
    within_tenant(company) do
      record = TripHistory::Record.call(TripOccurrence.find(occ.id))
      expect(record).to include(outcome: "missed", outcome_label: "Missed", can_correct: false, not_run: { kind: "missed", at: occ.missed_at })
      expect(TripHistoryQuery.new(TripOccurrence.all, { outcome: [ "missed" ] }).call.map(&:id)).to eq([ occ.id ])
    end
  end

  it "is billed to the client and due to the operator, but not paid to the driver" do
    within_tenant(company) do
      operator = create(:operator)
      occ = run(client: trip.client, price: 90, operator:, operator_cost: 60)
      travel_to nine + 3.hours
      Occurrences::Complete.call
      expect(ClientInvoices::Billable.call(month: day).flat_map(&:bill).map(&:id)).to include(occ.id)
      expect(occ.reload.billable_done?).to be(true)
      expect(Pay::DriverMonth.status(occ, Time.current)).to eq("missed")
    end
  end
end
