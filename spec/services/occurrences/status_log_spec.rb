require "rails_helper"

# V8-R2: the stored status changes only on lifecycle events (TripOccurrence aasm), and each event that changes it writes one
# occurrence_status_changes row (from, to, event, who, source, at).
RSpec.describe "Run lifecycle and status log" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }
  let(:vehicle) { within_tenant(company) { create(:vehicle) } }
  let(:now) { Time.zone.local(2026, 11, 5, 10, 0) }
  let(:trip) { within_tenant(company) { create(:trip, starts_on: now.to_date - 3) } }

  def run(starts:, ends:, **attrs)
    within_tenant(company) do
      TripOccurrence.create!(trip:, date: now.to_date, start_time: (starts.hour * 60) + starts.min, end_time: (ends.hour * 60) + ends.min,
                             starts_at: starts, ends_at: ends, kind: trip.kind, trip_label: trip.decorate.trip_id,
                             slot_no: (@slot = @slot.to_i + 1), run_key: "r#{@slot}", **attrs)
    end
  end

  def log(occ) = within_tenant(company) { occ.status_changes.reload.map { it.slice(:from_status, :to_status, :event, :source, :by_user_id, :by_client).symbolize_keys } }

  before { travel_to now }

  it "cancel and restore: one row each, who cancelled comes from the log" do
    occ = run(starts: now + 1.hour, ends: now + 2.hours, vehicle:)
    within_tenant(company) do
      Occurrences::Edit.new(occ, user).cancel!(by_client: true, source: "portal")
      expect(occ.reload.cancelled_by).to eq(user)
      Occurrences::Edit.new(occ, user).restore!
    end
    expect(occ.reload).to have_attributes(status: "scheduled", cancelled_by: nil, cancelled_at: nil)
    expect(log(occ)).to eq([
      { from_status: "scheduled", to_status: "cancelled", event: "cancel", source: "portal", by_user_id: user.id, by_client: true },
      { from_status: "cancelled", to_status: "scheduled", event: "restore", source: "os", by_user_id: user.id, by_client: false }
    ])
  end

  it "restore goes back to what the clock says" do
    occ = run(starts: now - 3.hours, ends: now - 2.hours, vehicle:, status: "cancelled", cancelled_at: now - 5.hours)
    within_tenant(company) { Occurrences::Edit.new(occ, user).restore! }
    expect(occ.reload.status).to eq("missed")
    expect(log(occ).last).to include(from_status: "cancelled", to_status: "missed", event: "restore")
  end

  it "the Completed switch on and off, and Force End, say who in the log" do
    missed = run(starts: now - 3.hours, ends: now - 2.hours, vehicle:, status: "missed")
    within_tenant(company) { Occurrences::Edit.new(missed, user).office_done!(true) }
    expect(within_tenant(company) { missed.reload.ended_by }).to eq(user)
    expect(missed).to have_attributes(status: "completed", completed_via: "office")
    within_tenant(company) { Occurrences::Edit.new(missed, user).office_done!(false) }
    expect(missed.reload).to have_attributes(status: "missed", completed_via: nil, ended_by: nil)
    expect(log(missed).map { it[:event] }).to eq(%w[office_done office_undo])

    live = run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour, vehicle:)
    within_tenant(company) { Occurrences::Edit.new(live, user).force_end! }
    expect(log(live)).to eq([ { from_status: "scheduled", to_status: "completed", event: "force_end", source: "os", by_user_id: user.id, by_client: false } ])
  end

  it "the Complete job writes miss / complete rows dated when they became due" do
    missed = run(starts: now - 3.hours, ends: now - 2.hours, vehicle:)
    done = run(starts: now - 2.hours, ends: now - 1.hour, started_at: now - 2.hours, ended_at: now - 70.minutes, vehicle:)
    run(starts: now - 2.hours, ends: now - 1.hour) # no bus: not completed by the clock (V8-A2)
    within_tenant(company) { Occurrences::Complete.call }
    rows = within_tenant(company) { OccurrenceStatusChange.order(:occurrence_id).pluck(:occurrence_id, :event, :source, :at, :note) }
    expect(rows).to eq([ [ missed.id, "miss", "job", now - 1.hour, nil ], [ done.id, "complete", "job", now - 70.minutes, "driver" ] ])
    expect(missed.reload.missed_at).to eq(now - 1.hour)
  end

  it "a late start sent offline moves a missed run back, by the driver" do
    occ = run(starts: now - 3.hours, ends: now - 2.hours, vehicle:, status: "missed")
    within_tenant(company) { Occurrences::DriverProgress.call(occ, :start, at: now - 170.minutes) }
    expect(log(occ)).to eq([ { from_status: "missed", to_status: "scheduled", event: "driver_start", source: "driver", by_user_id: nil, by_client: false } ])
  end

  it "Move off its bus puts a missed run back by the clock, logged as bus_change" do
    occ = run(starts: now - 3.hours, ends: now - 2.hours, vehicle:, status: "missed")
    within_tenant(company) { Occurrences::Move.call(occurrence: occ, vehicle: nil, scope: "one", user:) }
    expect(occ.reload).to have_attributes(status: "scheduled", completed_via: nil)
    expect(log(occ)).to eq([ { from_status: "missed", to_status: "scheduled", event: "bus_change", source: "os", by_user_id: user.id, by_client: false } ])
  end

  it "refuses an event the status does not allow" do
    occ = run(starts: now + 1.hour, ends: now + 2.hours, vehicle:)
    expect { occ.office_undo }.to raise_error(AASM::InvalidTransition)
    expect { occ.driver_start }.to raise_error(AASM::InvalidTransition)
    expect(occ.may_cancel?).to be(true)
  end

  it "Sync deletes a run the trip no longer makes with its log rows (a restored run has nothing else on it)" do
    @slot = 8 # a slot the trip does not have
    occ = run(starts: now + 1.hour, ends: now + 2.hours, vehicle:)
    within_tenant(company) do
      occ.status_changes.create!(company:, to_status: "scheduled", from_status: "cancelled", event: "restore", source: "os", at: now)
      Occurrences::Sync.call(trips: [ trip ], from: now.to_date, to: now.to_date)
      expect([ TripOccurrence.exists?(occ.id), OccurrenceStatusChange.exists?(occurrence_id: occ.id) ]).to eq([ false, false ])
    end
  end
end
