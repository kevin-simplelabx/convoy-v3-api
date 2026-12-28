require "rails_helper"

# V8-A2: a run's status follows the driver, not the clock. A booking whose dates passed is Trip Not Completed until every
# confirmed trip's runs were completed; Live Ops says Not Started; a past run with no bus is Not Run in Trip History; the
# office can mark a Not Started run Completed. (The status table itself: spec/models/run_status_spec.rb.)
RSpec.describe "Run status follows the driver" do
  let(:company) { create(:company, code: "SD") }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      { small:, client: create(:client, name: "Google", email: "ops@google.com"), bus: create(:vehicle, plate: "PD1A", seats: 13) }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end

  def one_way(start) = { kind: "one_way", start_time: start, pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
                         vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }

  # A booking on 04/11 with one confirmed trip; its run, with the bus when bus: true.
  def confirmed_booking(start: "09:00", bus: true)
    post api_v1_bookings_path, params: { booking: { client_id: f[:client].id, coordinator_name: "Alex",
                                                    days: [ { date: "2026-11-04", trips: [ one_way(start) ] } ] } }, as: :json
    data = json[:data]
    post approve_api_v1_booking_trip_path(data.dig(:days, 0, :trips, 0, :id)), params: { trip_value: 1 }, as: :json
    expect(response).to have_http_status(:ok), response.body
    occ = within_tenant(company) do
      run = TripOccurrence.find_by!(trip: Trip.find_by!(booking_trip_id: data.dig(:days, 0, :trips, 0, :id)))
      Occurrences::Move.call(occurrence: run, vehicle: f[:bus], scope: "one", user:) if bus
      run.reload
    end
    [ data[:id], occ ]
  end

  def booking(id) = (get(api_v1_booking_path(id)) && json[:data])

  # The Convoy App's words for the booking and its trip: [booking, trip].
  def app_status(id)
    within_tenant(company) do
      b = Booking.find(id)
      runs = ConvoyApp::Bookings::Runs.load([ b ])
      [ ConvoyApp::Bookings::Status.booking(b, runs), ConvoyApp::Bookings::Status.trip(b.trips.first, b, runs) ]
    end
  end
  def tab_ids(tab) = (get(api_v1_bookings_path, params: { tab: }) && json[:data].pluck(:id))

  it "says Trip Not Completed on a booking whose dates passed until the driver (or the office) completes its run" do
    id, occ = confirmed_booking
    travel_to Time.zone.local(2026, 11, 5, 10, 0)
    within_tenant(company) { Occurrences::Complete.call }
    expect(occ.reload.status).to eq("missed")
    expect(booking(id)).to include(tab: "approved", status_label: "Trip Not Completed")
    expect([ tab_ids("approved"), tab_ids("completed") ]).to eq([ [ id ], [] ])
    expect(app_status(id)).to eq(%w[not_completed not_completed])

    patch office_done_api_v1_occurrence_path(occ.id), params: { done: true }, as: :json
    expect(json[:data]).to include(status: "completed", grid_status: "done")
    expect(booking(id)).to include(tab: "completed", status_label: "Completed")
    expect([ tab_ids("approved"), tab_ids("completed") ]).to eq([ [], [ id ] ])
    expect(app_status(id)).to eq(%w[completed done])
  end

  it "counts a booking completed once the driver ended its run, and a cancelled run does not hold it" do
    id, occ = confirmed_booking
    travel_to Time.zone.local(2026, 11, 4, 9, 30)
    expect(booking(id)).to include(tab: "approved", status_label: "Assigned")
    within_tenant(company) { occ.update!(started_at: Time.zone.local(2026, 11, 4, 9, 0), ended_at: Time.zone.local(2026, 11, 4, 9, 50)) }
    travel_to Time.zone.local(2026, 11, 5, 10, 0)
    expect(booking(id)).to include(tab: "completed", status_label: "Completed")

    other, run = confirmed_booking(start: "15:00")
    within_tenant(company) { Occurrences::Edit.new(run, user).cancel!(by_client: true) }
    expect(booking(other)).to include(tab: "completed")
  end

  it "shows Not Started on Live Ops with the reason, and lets the office mark it Completed" do
    _, occ = confirmed_booking
    travel_to Time.zone.local(2026, 11, 4, 9, 20)
    within_tenant(company) do
      run = LiveViews::Run.new(occ.reload, now: Time.current, sites: [], site_of_school: {})
      expect([ run.status, run.open? ]).to eq([ "not_started", true ])
      expect(run.attention).to include({ code: "not_started", message: "Not started. Due at 9:00\u00a0AM" })
      expect(run.bus).to be_nil
      expect(Pay::DriverMonth.status(occ, Time.current)).to eq("not_started")
    end

    get list_api_v1_occurrences_path, params: { from: "2026-11-04", to: "2026-11-04", status_group: "not_started" }
    expect(json[:data].pluck(:id)).to eq([ occ.id ])
    expect(json.dig(:meta, :counts)).to include(not_started: 1, live: 0)

    patch office_done_api_v1_occurrence_path(occ.id), params: { done: true }, as: :json
    expect(json[:data]).to include(status: "completed", completed_via: "office")
    patch office_done_api_v1_occurrence_path(occ.id), params: { done: false }, as: :json
    expect(json[:data]).to include(status: "scheduled", grid_status: "not_started")
  end

  it "keeps a past run with no bus unassigned: Not Run in Trip History, nothing for the Portal to show as ended" do
    _, occ = confirmed_booking(bus: false)
    travel_to Time.zone.local(2026, 11, 5, 10, 0)
    within_tenant(company) { Occurrences::Complete.call }
    expect(occ.reload).to have_attributes(status: "scheduled", completed_via: nil)
    expect(occ.grid_status).to eq("unassigned")
    expect(Portal::RunState.call(occ)).to eq("scheduled")

    get api_v1_trip_history_path, params: { from: "2026-11-04", to: "2026-11-05" }
    row = json[:data].find { it[:id] == occ.id }
    expect(row).to include(outcome: "not_run", outcome_label: "Not Run (No Vehicle)")
    get api_v1_trip_history_run_path(occ.id)
    expect(json[:data]).to include(outcome: "not_run", can_correct: false, not_run: { kind: "no_vehicle", at: occ.starts_at.iso8601(3) })
  end
end
