require "rails_helper"

# V8-A3: a cancelled run can be moved, re-timed and given another bus while it stays cancelled, and nobody is told
# (no driver line, no bus change notice). Restore brings it back where it is now, tells its driver (trip.restored, push
# with trip_id / run_date / at / by) and the person who booked when we cancelled it (E9 confirmed); a run the client
# cancelled comes back with no email and booking_trip_cancelled. Today is Tuesday 03/11/2026 05:00.
RSpec.describe "Cancelled runs" do
  include ActiveJob::TestHelper

  let(:company) { create(:company, name: "SimpleDrive") }
  let(:admin) { create(:user, :admin, company:, name: "Mei Ling") }
  let(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      siti = create(:driver, name: "Siti", phone: "+6598765432")
      a = create(:vehicle, plate: "PD3318K")
      b = create(:vehicle, plate: "PD4472H")
      a.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      b.driver_schedules.create!(driver: siti, starts_on: Date.new(2026, 10, 1))
      trip = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "ad_hoc", client_id: create(:client, name: "Google").id, title: "Google Shuttle", starts_on: "2026-11-03", days: [ 1, 2, 3, 4, 5 ],
        end_mode: "never", start_time: "08:00", end_time: "09:00", price: 100, trip_value: 1,
        stops_attributes: [ { position: 0, name: "Jurong East", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type).id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: a.id } ]
      }).trip
      { kumar:, siti:, a:, b:, trip: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 3, 5, 0)
    f
    within_tenant(company) { DriverNotification.delete_all } # the New recurring trip line
    sign_in_as(admin)
  end

  def run_on(date) = within_tenant(company) { TripOccurrence.find_by!(trip_id: f[:trip].id, date:) }
  def lines(driver) = within_tenant(company) { DriverNotification.where(driver_id: driver.id).order(:id).pluck(:kind) }
  def notices = within_tenant(company) { BusChangeNotice.count }

  def act(path, occ, **params)
    patch path, params: { lock_version: occ.reload.lock_version, **params }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def cancel(occ, **params) = act(cancel_api_v1_occurrence_path(occ.id), occ, **params)
  def restore(occ) = act(restore_api_v1_occurrence_path(occ.id), occ)

  def move(occ, vehicle)
    post move_api_v1_occurrence_path(occ.id), params: { vehicle_id: vehicle.id, scope: "one", lock_version: occ.reload.lock_version }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
  end

  def card(token, occ)
    get api_v1_driver_app_run_path(occ.id), headers: as(token)
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  it "moves and re-times a cancelled run silently; Restore keeps the new bus and time and tells the driver it has now" do
    occ = run_on(Date.new(2026, 11, 3))
    data = cancel(occ)
    expect(data).to include(status: "cancelled", cancelled_by: "Mei Ling", booking_trip_cancelled: false)
    expect(lines(f[:kumar])).to eq(%w[trip.cancelled])
    expect(card(driver_token("91234567"), occ)).to include(status: "cancelled", cancelled: { at: Time.current.as_json, by: "Mei Ling" }, back: nil)

    sign_in_as(admin)
    data = act(time_api_v1_occurrence_path(occ.id), occ, scope: "today", start_time: "08:30", note: "Road works")
    expect(data).to include(status: "cancelled", start_time: "08:30", usual_start_time: "08:00", shift_minutes: 30)
    expect(data[:time_change]).to include(from: "08:00", to: "08:30", minutes: 30, note: "Road works")
    move(occ, f[:b])
    expect(run_on(occ.date)).to have_attributes(status: "cancelled", vehicle_id: f[:b].id, driver_id: f[:siti].id)
    expect(lines(f[:kumar])).to eq(%w[trip.cancelled]) # no time_changed, no "given to another driver"
    expect(lines(f[:siti])).to be_empty
    expect(notices).to eq(0)

    travel 10.minutes
    data = restore(occ)
    expect(data).to include(status: "scheduled", vehicle_id: f[:b].id, start_time: "08:30", grid_status: "ok")
    expect(lines(f[:siti])).to eq(%w[trip.restored])
    expect(lines(f[:kumar])).to eq(%w[trip.cancelled])
    within_tenant(company) do
      expect(run_on(occ.date).status_changes.map { [ it.event, it.to_status ] }.last(2)).to eq([ %w[cancel cancelled], %w[restore scheduled] ])
    end
    expect(card(driver_token("98765432"), occ)).to include(status: "scheduled", cancelled: nil, back: { at: Time.current.as_json, by: "Mei Ling" })
  end

  it "still tells the drivers and riders about a run that is not cancelled (control)" do
    occ = run_on(Date.new(2026, 11, 3))
    move(occ, f[:b])
    expect(lines(f[:siti])).to include("run_assigned")
    expect(notices).to eq(1)
  end

  it "pushes trip.cancelled / trip.restored with trip_id, run_date, at and by, never the reason" do
    token = driver_token("91234567")
    put api_v1_driver_app_device_path, params: { device: { platform: "android", push_token: "fcm-kumar" } }, headers: as(token), as: :json
    sign_in_as(admin)
    occ = run_on(Date.new(2026, 11, 3))
    perform_enqueued_jobs { cancel(occ) }
    travel 5.minutes
    perform_enqueued_jobs { restore(occ) }
    expect(fake_push.sent.map { it[:data].slice(:kind, :trip_id, :run_date, :at, :by) }).to eq([
      { kind: "trip.cancelled", trip_id: occ.id.to_s, run_date: "2026-11-03", at: (Time.current - 5.minutes).iso8601, by: "Mei Ling" },
      { kind: "trip.restored", trip_id: occ.id.to_s, run_date: "2026-11-03", at: Time.current.iso8601, by: "Mei Ling" }
    ])
    expect(fake_push.sent.map { it[:title] }).to eq([ "Trip cancelled", "Trip back on" ])
  end

  it "restores a run after its start: the status follows the driver (Not Started), no driver line once it has started" do
    occ = run_on(Date.new(2026, 11, 3))
    cancel(occ)
    travel_to Time.zone.local(2026, 11, 3, 8, 15)
    expect(restore(occ)).to include(status: "scheduled", grid_status: "not_started")
    expect(lines(f[:kumar])).to eq(%w[trip.cancelled])
  end

  it "re-times a run in the horizon without telling anyone while it is cancelled" do
    occ = run_on(Date.new(2026, 11, 10))
    cancel(occ)
    act(time_api_v1_occurrence_path(occ.id), occ, scope: "today", start_time: "07:45")
    act(time_api_v1_occurrence_path(occ.id), occ, scope: "reset")
    expect(lines(f[:kumar])).to be_empty # next week: no cancel line either (today / tomorrow only)
  end

  describe "runs of a booking" do
    # A console booking, approved: its run is made from the booking trip.
    let(:booking_trip) do
      post api_v1_bookings_path, params: { booking: { client_id: f[:trip].client_id, coordinator_name: "Alex Hwang", days: [ { date: "2026-11-03", trips: [
        { kind: "one_way", start_time: "08:00", pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
          vehicles: [ { vehicle_type_id: f[:trip].vehicle_requirements.first.vehicle_type_id, count: 1 } ] }
      ] } ] } }, as: :json
      raise response.body unless response.status == 201
      within_tenant(company) do
        bt = Booking.find(json.dig(:data, :id)).trips.first
        Bookings::Approve.call(trip: bt, user: admin, trip_value: 1)
        bt.reload
      end
    end
    let(:occ) { within_tenant(company) { TripOccurrence.find_by!(trip: Trip.where(booking_trip_id: booking_trip.id)) } }

    before do
      occ # approved before the spy: Approve sends its own E9
      allow(Bookings::Emails).to receive(:update)
    end

    it "sends E9 confirmed when a run we cancelled is restored" do
      booking = within_tenant(company) { booking_trip.booking }
      cancel(occ)
      expect(Bookings::Emails).to have_received(:update).with(booking, "cancelled", trips: [ booking_trip ])
      expect(restore(occ)).to include(booking_trip_cancelled: false)
      expect(Bookings::Emails).to have_received(:update).with(booking, "confirmed", trips: [ booking_trip ])
    end

    it "restores a run the client cancelled with no email; the booking trip stays cancelled" do
      move(occ, f[:a])
      within_tenant(company) { booking_trip.update_columns(status: "cancelled") } # rubocop:disable Rails/SkipsModelValidations
      expect(cancel(occ, by_client: true)).to include(booking_trip_cancelled: true)
      expect(card(driver_token("91234567"), occ)).to include(cancelled: include(by: "Client"))
      sign_in_as(admin)
      expect(restore(occ)).to include(status: "scheduled", booking_trip_cancelled: true)
      expect(Bookings::Emails).not_to have_received(:update)
      expect(card(driver_token("91234567"), occ)).to include(back: include(by: "Mei Ling"))
      within_tenant(company) { expect(booking_trip.reload.status).to eq("cancelled") }
    end
  end
end
