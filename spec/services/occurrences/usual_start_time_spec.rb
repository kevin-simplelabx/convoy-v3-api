require "rails_helper"

# V8-R6: trip_occurrences.usual_start_time = the trip / timetable / route time with its Every Run From changes, before the
# calendar's Changed Times / Early / Late and This Date Only; written by the generators, kept by Sync, and filled once on
# stored runs by Occurrences::UsualStartBackfill (verify still all match).
RSpec.describe "Run usual start time", :tenant do
  let(:bus) { create(:vehicle, plate: "PD1A") }
  let(:calendar) { create(:calendar) }
  let(:user) { create(:user, :admin, company: ActsAsTenant.current_tenant) }

  # Monday 2 Nov 2026, 06:00 in Singapore
  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  def trip
    @trip ||= create(:trip, :weekdays, starts_on: Date.new(2026, 10, 26), start_time: "08:00", end_time: "09:00", price: 100, calendar:).tap do |t|
      t.vehicle_slots.create!(slot_no: 1, vehicle: bus)
      Occurrences::Sync.call(trips: [ t ])
    end
  end

  def run_on(date) = TripOccurrence.find_by!(trip:, date:)

  it "stays the usual time through a calendar shift and This Date Only, and follows Every Run From" do
    trip
    calendar.days.create!(kind: "shift", starts_on: Date.new(2026, 11, 4), shift_minutes: 60)
    Occurrences::Sync.call(trips: [ trip ])
    expect(run_on(Date.new(2026, 11, 4))).to have_attributes(start_time_hm: "09:00", usual_start_time_hm: "08:00", shift_minutes: 0)

    occ = run_on(Date.new(2026, 11, 5))
    Occurrences::Edit.new(occ, user).shift_today!("08:20")
    expect(occ.reload).to have_attributes(start_time_hm: "08:20", usual_start_time_hm: "08:00")
    expect(occ.decorate.time_change_info).to include(from: "08:00", to: "08:20", minutes: 20)

    moved = Trip.includes(*Trip::FULL_INCLUDES).find(trip.id) # Every Run From (Occurrences::Edit#move_from_here!)
    Trips::SaveFrom.call(trip: moved, from: Date.new(2026, 11, 9), user: user, attributes: Trips::MoveTime.attributes(moved, 30))
    Occurrences::Sync.call(trips: [ trip.reload ])
    expect(run_on(Date.new(2026, 11, 6))).to have_attributes(usual_start_time_hm: "08:00")
    expect(run_on(Date.new(2026, 11, 9))).to have_attributes(start_time_hm: "08:30", usual_start_time_hm: "08:30")
    expect(Occurrences::Verify.call).to be_empty
  end

  it "is the route time on School Bus runs" do
    school = School.create!(name: "St. Stephen's School", short_name: "SSS")
    plan = school.plans.create!(name: "Term 4 PM", session: "pm", effective_from: Date.new(2026, 10, 1))
    route = plan.routes.create!(number: 1, label: "PM 1", start_time: "13:00", end_time: "13:50", riders_count: 3)
    Occurrences::Sync.call(routes: [ route ])
    occ = TripOccurrence.find_by!(school_route: route, date: Date.new(2026, 11, 3))
    Occurrences::Edit.new(occ, user).shift_today!("12:30")
    expect(occ.reload).to have_attributes(start_time_hm: "12:30", usual_start_time_hm: "13:00")
  end

  it "is filled once on stored runs, past and future, keeping their digest and version (backfill)" do
    trip
    calendar.days.create!(kind: "shift", starts_on: Date.new(2026, 11, 4), shift_minutes: 60)
    Occurrences::Sync.call(trips: [ trip ])
    # As before V8-R6: no usual time, and the digest of a Row without it.
    TripOccurrence.find_each do |o|
      row = Occurrences::Generator.new(context: Calendars::Context.for(ActsAsTenant.current_tenant, from: o.date, to: o.date), fleet: Occurrences::Fleet.new)
                                  .rows(trip, o.date, o.date).first
      old = Digest::MD5.hexdigest(row.to_h.except(:trip_id, :school_route_id, :date, :trip_run_id, :slot_no, :part, :usual_start_time).to_json)
      o.update_columns(usual_start_time: nil, source_digest: old) # rubocop:disable Rails/SkipsModelValidations
    end
    versions = TripOccurrence.order(:date).pluck(:lock_version)

    result = Occurrences::UsualStartBackfill.call
    expect(result).to eq(generated: TripOccurrence.count, fallback: 0)
    expect(TripOccurrence.where(usual_start_time: nil)).to be_empty
    expect(run_on(Date.new(2026, 10, 27)).usual_start_time_hm).to eq("08:00")
    expect(run_on(Date.new(2026, 11, 4))).to have_attributes(start_time_hm: "09:00", usual_start_time_hm: "08:00")
    expect(TripOccurrence.order(:date).pluck(:lock_version)).to eq(versions)
    expect(Occurrences::Verify.call).to be_empty
    expect(Occurrences::UsualStartBackfill.call).to eq(generated: 0, fallback: 0)
  end
end
