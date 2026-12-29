require "rails_helper"

# V9-C2: the Changes box of Edit Trip. The preview lists what the save records, and saves nothing.
RSpec.describe "Edit Trip: Changes box" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }
  let(:bus) do
    within_tenant(company) { create(:vehicle, plate: "PC1111A").tap { it.driver_schedules.create!(driver: create(:driver, name: "Ahmad"), starts_on: Date.new(2026, 1, 1)) } }
  end

  before { travel_to Time.zone.local(2027, 2, 3, 12, 0) } # Wednesday

  def make(**attrs)
    trip = within_tenant(company) do
      Trips::Save.call(trip: Trip.new, user:, attributes: {
        kind: "ad_hoc", client: create(:client), title: "Office Bus", starts_on: "2027-01-04", days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: "2027-03-31",
        start_time: "07:15", end_time: "08:00", price: 50, stop_times_set: true,
        stops_attributes: [ { position: 0, name: "Bishan", use: "pu", scheduled_time: "07:15" }, { position: 1, name: "Novena", use: "both", scheduled_time: "07:30" },
                            { position: 2, name: "MBC", use: "do", scheduled_time: "08:00" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type).id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
      }.merge(attrs)).trip
    end
    sign_in_as(user)
    trip
  end

  def school_run
    make(kind: "school_run", direction: "to_school", stop_times_set: false, stops_attributes: [
      { position: 0, name: "Blk 1", scheduled_time: "07:15", students_attributes: [ { position: 0, name: "Ann", class_name: "P1", phone: "91234567" } ] },
      { position: 1, name: "Blk 2", scheduled_time: "07:25", students_attributes: [ { position: 0, name: "Cai", phone: "92345678" }, { position: 1, name: "Dan", phone: "93456789" } ] },
      { position: 2, name: "School", scheduled_time: "07:50" }
    ])
  end

  def stops(trip) = within_tenant(company) { Trip.find(trip.id).stops.includes(:students).to_a.each { it.students.to_a } }

  def preview(trip, edit, **which)
    post changes_preview_api_v1_trip_path(trip.id), params: { **which, trip: edit }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def words(list) = list.map { it.values_at(:text, :was, :note).compact.map { |t| t.tr(" ", " ") }.join(" / ") }

  # The same list on the save, and nothing written by the preview.
  def same_list(trip, edit, **which)
    tables = [ Trip, TripRevision, TripStop, TripStopStudent, TripRun, RouteChange, TripOccurrence, Audited::Audit ]
    before = -> { within_tenant(company) { tables.map(&:count) + [ Trip.find(trip.id).lock_version, Trip.find(trip.id).updated_at ] } }
    data = nil
    expect { data = preview(trip, edit, **which) }.not_to(change(&before))
    patch api_v1_trip_path(trip.id), params: { **which, trip: edit }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:meta, :route_change, :changes)).to eq(data[:changes])
    data
  end

  it "lists times, stops moved, added and taken off, as the save does" do
    trip = make
    first, middle, last = stops(trip)
    data = same_list(trip, { stops_attributes: [ { id: first.line_id, scheduled_time: "07:00", name: "Bishan MRT" }, { id: middle.line_id, _destroy: true },
                                                 { id: last.line_id, position: 3 }, { position: 1, name: "Toa Payoh", use: "both", scheduled_time: "07:20" }, { position: 2, name: "Orchard", use: "do" } ] },
                     from: "2027-02-10")
    expect(words(data[:changes])).to eq([ "Start 7:00 AM / 7:15 AM / 15 min earlier", "Bishan MRT / Bishan / Stop moved", "Toa Payoh / New stop, 7:20 AM", "Orchard / New stop", "Novena / Stop taken off" ])
    expect(data[:which_days]).to eq(from: "2027-02-10", one_day: false, min: "2027-02-03", default_from: "2027-02-04", one_day_allowed: true, first_run: "2027-02-10", until: "2027-03-31",
                                    back_on: nil, error: nil)
    expect(data[:tell]).to include(before: "2027-02-10T07:00:00.000+08:00", last_working_day_at: "2027-02-09T09:00:00.000+08:00", at_once: false,
                                   driver: { count: 1, names: [ "Ahmad" ] }, others: nil)
  end

  it "lists students who join, move and leave, and counts their parents once" do
    trip = school_run
    one, two, school = stops(trip)
    cai, dan = two.students.to_a
    data = same_list(trip, { stops_attributes: [ { id: one.line_id, students_attributes: [ { id: one.students.first.id }, { position: 1, name: "Cai", phone: "92345678" }, { position: 2, name: "Ivy", phone: "91234567" } ] },
                                                 { id: two.line_id, students_attributes: [ { id: cai.id, _destroy: true }, { id: dan.id, _destroy: true } ] }, { id: school.line_id } ] },
                     from: "2027-02-15")
    expect(words(data[:changes])).to eq([ "Cai / Changes stop, to Blk 1", "Ivy / New student, Blk 1", "Dan / Leaves" ])
    expect(data.dig(:tell, :others)).to eq(who: "parents", families: 2, messaged: false)
    expect(json.dig(:meta, :route_change, :others)).to include(families: 2, state: "recorded")
  end

  it "lists shuttle runs, days, standby and notes; riders are told" do
    trip = make(kind: "corporate_shuttle", route_label: "MBC", vehicles_count: 1, price_by: "all", price_table: [ { row: "all", col: "all", amount: 50 } ], start_time: nil, end_time: nil,
                stops_attributes: [ { position: 0, name: "Bishan", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
                runs_attributes: [ { direction: 1, position: 0, times: %w[08:00 08:30] }, { direction: 1, position: 1, times: %w[09:00 09:30] } ])
    late = within_tenant(company) { Trip.find(trip.id).runs.last }
    data = same_list(trip, { days: [ 1, 3 ], notes: "Gate B", runs_attributes: [ { id: late.line_id, times: %w[09:15 09:45] }, { direction: 1, position: 2, times: %w[10:00 10:30] } ],
                             standby_attributes: { same: true, minutes: 15 } }.tap { |e| e[:runs_attributes].unshift({ id: within_tenant(company) { Trip.find(trip.id).runs.first.line_id }, standby_needed: true }) }, from: "2027-02-09")
    expect(words(data[:changes])).to eq([ "Mon, Wed / Mon to Fri / Days it runs", "9:15 AM run / 9:00 AM / 15 min later", "10:00 AM run / New", "At the first stop, 15 min before / Standby", "Notes / Added" ])
    expect(data[:which_days]).to include(one_day_allowed: false, first_run: "2027-02-10")
    expect(data.dig(:tell, :others)).to eq(who: "riders", families: nil, messaged: true)
  end

  it "has no Which Days for a one-off; moved to a later date, people are told before the old one" do
    trip = make(days: [], end_mode: "none", ends_on: nil, starts_on: "2027-02-10")
    data = same_list(trip, { starts_on: "2027-02-17" })
    expect(words(data[:changes])).to eq([ "Wed 17 Feb / Wed 10 Feb / New date" ])
    expect(data[:which_days]).to be_nil
    expect(data[:tell]).to include(before: "2027-02-10T07:15:00.000+08:00", last_working_day_at: "2027-02-09T09:00:00.000+08:00", driver: { count: 1, names: [ "Ahmad" ] })
  end

  it "says when the trip is back to normal after One Day, and what is wrong with a date" do
    trip = make
    expect(preview(trip, { notes: "x" }, from: "2027-02-12", one_day: true)[:which_days]).to include(first_run: "2027-02-12", until: "2027-02-12", back_on: "2027-02-15", error: nil)
    expect(preview(trip, { notes: "x" }, from: "2027-02-13", one_day: true).dig(:which_days, :error)).to include(field: "from", message: /does not run on/)
    expect(preview(trip, { notes: "x" }, from: "2027-02-01").dig(:which_days, :error)).to include(field: "from", message: /has passed/)
    expect(preview(trip, { notes: "x", days: [ 1 ] }, from: "2027-02-12", one_day: true).dig(:which_days, :error)).to include(field: "one_day")
    ends = preview(trip, { notes: "x", ends_on: "2027-03-15" }, from: "2027-02-12", one_day: true)[:which_days]
    expect(ends).to include(one_day_allowed: false, error: include(field: "one_day", message: /end of the series/))
    starts = preview(trip, { notes: "x", starts_on: "2027-02-12" }, from: "2027-02-12", one_day: true)[:which_days]
    expect(starts).to include(one_day_allowed: false, error: include(field: "one_day", message: /start of the series/))
    expect(preview(trip, { notes: "x" }, opened_on: "2027-02-22")[:which_days]).to include(default_from: "2027-02-22", from: "2027-02-22")
  end

  it "lists nothing for a price or office change, and names what changes on every date" do
    trip = make
    data = preview(trip, { price: 90, requestor_name: "Priya", notes: "" }, from: "2027-02-10")
    expect(data).to include(changes: [], tell: nil, every_date_fields: [ "requestor_name" ])
    patch api_v1_trip_path(trip.id), params: { from: "2027-02-10", trip: { price: 90 } }, as: :json
    expect(json[:meta]).to include(route_change: nil, every_date: true)
  end

  it "answers while the form is incomplete, and for a run on the road" do
    trip = make(start_time: "11:45", end_time: "13:00", stop_times_set: false, stops_attributes: [ { position: 0, name: "Bishan", use: "pu" }, { position: 1, name: "MBC", use: "do" } ])
    data = preview(trip, { stops_attributes: [ { position: 5, name: "", use: "do" } ], client_id: nil, notes: "x" }, from: "2027-02-03")
    expect(words(data[:changes])).to eq([ "Notes / Added" ])
    expect(data[:tell][:at_once]).to be(true)
  end

  it "shows the changes on the trip and in the run's drawer until a week after they start" do
    trip = make
    patch api_v1_trip_path(trip.id), params: { from: "2027-02-10", trip: { notes: "Gate B" } }, as: :json
    get api_v1_trip_path(trip.id)
    expect(json.dig(:data, :changes).sole).to include(from: "2027-02-10", show_until: "2027-02-17", driver: { state: "waiting", at: "2027-02-09T09:00:00.000+08:00", count: 0, names: [] })
    get api_v1_occurrence_path(within_tenant(company) { TripOccurrence.find_by!(trip_id: trip.id, date: "2027-02-10").id })
    expect(json.dig(:data, :trip, :changes).sole[:changes].sole).to include(kind: "notes")
  end

  it "is not for a Convoy Admin or another company" do
    trip = make
    admin = create(:user, :convoy_admin)
    sign_in_as(admin)
    ActsAsTenant.without_tenant { AllowlistedJwt.where(user_id: admin.id).update_all(company_id: company.id) }
    post changes_preview_api_v1_trip_path(trip.id), params: { trip: { notes: "x" } }, as: :json
    expect(response).to have_http_status(:forbidden)
    sign_in_as(create(:user, :admin, company: create(:company)))
    post changes_preview_api_v1_trip_path(trip.id), params: { trip: { notes: "x" } }, as: :json
    expect(response).to have_http_status(:not_found)
  end
end
