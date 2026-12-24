require "rails_helper"

# V7-R4: completed_via says how a run became completed (driver | force_end | office | auto).
RSpec.describe "Occurrences completed_via" do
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

  before { travel_to now }

  it "the Complete job stamps auto, or driver when the driver already ended the run" do
    idle = run(starts: now - 2.hours, ends: now - 1.hour)
    ended = run(starts: now - 2.hours, ends: now - 1.hour, started_at: now - 2.hours, ended_at: now - 70.minutes)
    within_tenant(company) { Occurrences::Complete.call }
    expect([ idle.reload.completed_via, ended.reload.completed_via ]).to eq(%w[auto driver])
  end

  it "the office Force End Trip stamps force_end with who; restoring a past run is auto" do
    live = run(starts: now - 1.hour, ends: now + 1.hour, started_at: now - 1.hour, vehicle:)
    within_tenant(company) { Occurrences::Edit.new(live, user).force_end! }
    expect(live.reload).to have_attributes(status: "completed", completed_via: "force_end", ended_by_id: user.id)

    past = run(starts: now - 3.hours, ends: now - 2.hours, status: "cancelled", cancelled_at: now - 5.hours)
    within_tenant(company) { Occurrences::Edit.new(past, user).restore! }
    expect(past.reload).to have_attributes(status: "completed", completed_via: "auto")
  end
end
