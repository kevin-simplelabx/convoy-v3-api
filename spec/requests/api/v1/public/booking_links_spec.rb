require "rails_helper"

# Public booking link (V8-B2): the booker's page and the passengers' view-only page (what each shows, never a phone
# number, the email masked), the bus only from 24 hours before the pick-up, the last 4 digits and the 1-hour lock,
# cancel (free at once / a request with the fee, source link, a public request with no client) and accept, over after the
# last day, the privacy headers, and the per-IP limits (production only). Also the Booking ID on the OS booking.
RSpec.describe "Public booking link" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive", ops_phone: "+65 6123 4567", ops_email: "ops@simpledrive.sg") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy") }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      van = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ van ]))
      { van:, client: create(:client, name: "Tan Family"), bus: create(:vehicle, plate: "PC4821K", seats: 13, driver_name: "Ahmad Bin Ali", driver_phone: "+65 9000 1234") }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  def trip(start = "10:00") = { kind: "one_way", start_time: start, pax: 10, contact_name: "Ben Lim", contact_phone: "+65 9444 5566",
                                points: [ { name: "Bishan MRT", use: "pu", note: "Exit A" }, { name: "Gardens by the Bay", use: "do" } ],
                                vehicles: [ { vehicle_type_id: f[:van].id, count: 1 } ] }

  # A public-form request (no client) on 4 Nov; client: the office picked one; confirmed: approved; bus: PC4821K on its run.
  def booking(client: false, confirmed: false, bus: false, phone: "+65 9123 8842", days: [ { date: "2026-11-04", trips: [ trip ] } ])
    within_tenant(company) do
      b = Bookings::Save.call(booking: Booking.new, actor: nil, source: "public",
                              params: { coordinator_name: "Rachel Tan", coordinator_org: "Bishan Hikers", coordinator_email: "rachel.tan@example.com",
                                        coordinator_phone: phone, days: })
      b.reload.update!(client: f[:client]) if client || confirmed
      b.trips.reload.each { Bookings::Approve.call(trip: it, user: staff, trip_value: 1) } if confirmed
      if bus
        run = TripOccurrence.visible.find_by!(trip: Trip.kept.find_by!(booking_trip_id: b.trips.first.id))
        Occurrences::Move.call(occurrence: run, vehicle: f[:bus], scope: "one", user: staff, notice: "dont_send")
      end
      b.reload
    end
  end

  def page(b) = get(api_v1_public_booking_link_path(b.code))
  def cancel(b, scope: "booking", last4: "8842", **opts) = post(api_v1_public_booking_link_cancel_path(b.code), params: { scope:, last4:, **opts }, as: :json)

  it "shows the booker's page with no phone number, the email masked, the price and cancel; the view page shows only the trips" do
    b = booking
    get api_v1_public_booking_link_path(b.code.downcase)
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers).to include("X-Robots-Tag" => "noindex, nofollow", "Referrer-Policy" => "no-referrer", "Cache-Control" => "no-store")
    data = json[:data]
    expect(data).to include(view_only: false, state: "received", step: 1, last_day: "2026-11-04", code: b.code, number: b.number,
                            booking_url: "https://convoy.sg/booking/#{b.code}", view_url: "https://convoy.sg/view/#{b.view_code}",
                            booker: { name: "Rachel Tan", organisation: "Bishan Hikers", email: "r***@example.com" }, can_accept: false)
    expect(data[:company]).to include(name: "SimpleDrive", phone: "+65 6123 4567", email: "ops@simpledrive.sg")
    expect(data[:price]).to include(estimated: true, gst_on: true)
    expect(data[:price][:amount].to_d).to be_positive
    expect(data.dig(:days, 0, :trips, 0)).to include(status: "checking", contact_name: "Ben Lim", buses: [], tracking_token: nil)
    expect(data[:cancel]).to include(can_cancel: true)
    expect(data[:cancel][:choices].first).to include(key: "booking", request: false, action: "Cancel Now")
    expect(data[:check]).to include(last4_needed: true, contact_company: false, locked: false, tries_left: 5)
    expect(response.body).not_to include("9123", "8842", "9444", "rachel.tan@")

    get api_v1_public_booking_view_link_path(b.view_code)
    expect(response).to have_http_status(:ok)
    view = json[:data]
    expect(view.keys).to contain_exactly(:view_only, :state, :step, :last_day, :company, :days, :view_url)
    expect(view[:company].keys).to contain_exactly(:name, :initials, :logo, :time_format)
    expect(view.dig(:days, 0, :trips, 0).keys).not_to include(:price, :cancellation, :rejection_reason, :note)
    expect(response.body).not_to include(b.code, "9123", "Rachel", "price")
  end

  it "answers 404 for an unknown or malformed ID and 403 on a view-only ID asked to change anything" do
    b = booking
    get api_v1_public_booking_link_path("ZZZZZZZZ")
    expect(response).to have_http_status(:not_found)
    expect(json.dig(:error, :code)).to eq("not_found")
    get api_v1_public_booking_link_path("O0O0")
    expect(response).to have_http_status(:not_found)
    get api_v1_public_booking_link_path(b.view_code)
    expect(response).to have_http_status(:not_found)

    post api_v1_public_booking_view_link_step_path(b.view_code, "cancel"), params: { scope: "booking", last4: "8842" }, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(json.dig(:error, :code)).to eq("view_only")
    cancel(Struct.new(:code).new(b.view_code))
    expect(json.dig(:error, :code)).to eq("view_only")
    within_tenant(company) { expect(b.trips.reload.map(&:status)).to eq([ "pending" ]) }
  end

  it "shows the bus, the driver's first name and the tracking link only from 24 hours before the pick-up" do
    b = booking(confirmed: true, bus: true)
    page(b)
    trip = json.dig(:data, :days, 0, :trips, 0)
    expect(json[:data]).to include(state: "confirmed", step: 2)
    expect(trip).to include(status: "confirmed", buses: [], bus_open_at: "2026-11-03T10:00:00.000+08:00")

    travel_to Time.zone.local(2026, 11, 3, 10, 0)
    run = within_tenant(company) { TripOccurrence.visible.find_by!(trip: Trip.kept.find_by!(booking_trip_id: b.trips.first.id)) }
    link = within_tenant(company) { Occurrences::ShareTracking.call(run, staff) }
    page(b)
    expect(json[:data]).to include(step: 3)
    expect(json.dig(:data, :days, 0, :trips, 0)).to include(buses: [ { plate: "PC4821K", seats: 13, driver_first_name: "Ahmad" } ],
                                                             tracking_token: link.token, new_time: nil)
    expect(response.body).not_to include("9000", "Bin Ali")
    get api_v1_public_booking_view_link_path(b.view_code)
    expect(json.dig(:data, :days, 0, :trips, 0, :buses, 0, :plate)).to eq("PC4821K")
  end

  it "asks for the last 4 digits, locks cancel and accept for 1 hour after 5 wrong tries, and resets on a right answer" do
    b = booking
    cancel(b, last4: "")
    expect(json[:error]).to include(code: "last4_needed")
    expect(json.dig(:error, :fields, 0, :field)).to eq("last4")
    4.times { |i| cancel(b, last4: "1111").then { expect(json.dig(:error, :details, :tries_left)).to eq(4 - i) } }
    expect(json.dig(:error, :code)).to eq("last4_wrong")
    expect(json.dig(:error, :message)).to eq("These digits do not match the booking. Check the mobile number used to book: 1 try left")
    cancel(b, last4: "1111")
    expect(json[:error]).to include(code: "link_locked")
    expect(json.dig(:error, :message)).to eq("Too many wrong tries. Cancelling and accepting are locked until 10:00\u00a0AM. To change the booking now, call SimpleDrive on +65 6123 4567")
    cancel(b)
    expect(json.dig(:error, :code)).to eq("link_locked")
    page(b)
    expect(json.dig(:data, :check)).to include(locked: true)
    within_tenant(company) { expect(b.trips.reload.map(&:status)).to eq([ "pending" ]) }

    travel 61.minutes
    cancel(b, last4: "1111")
    expect(json.dig(:error, :details, :tries_left)).to eq(4)
    cancel(b)
    expect(response).to have_http_status(:ok), response.body
    within_tenant(company) { expect(b.reload).to have_attributes(link_failed_attempts: 0, link_locked_until: nil) }
    expect(within_tenant(company) { b.audits.where("audited_changes ? 'link_failed_attempts'").count }).to eq(0)
  end

  it "uses the booking user's mobile when there is no coordinator phone, and says to contact the company when there is none" do
    b = booking(phone: nil)
    cancel(b)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "contact_company", message: "This booking has no mobile number to check. To change it, call SimpleDrive on +65 6123 4567")
    page(b)
    expect(json.dig(:data, :check, :contact_company)).to be(true)
  end

  it "cancels a request with no client yet at once, free, on the booking link" do
    b = booking
    cancel(b, why: "Trip postponed")
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(state: "cancelled")
    expect(json.dig(:data, :cancel, :can_cancel)).to be(false)
    within_tenant(company) do
      row = b.cancellations.sole
      expect(row).to have_attributes(source: "link", kind: "cancellation", fee: 0, requested_by_name: "Rachel Tan", reason: "Trip postponed",
                                     bill_to_name: "Bishan Hikers", requested_by_id: nil)
      expect(BookingEvent.where(booking: b, kind: "client_cancelled").sole.message).to eq("Rachel Tan cancelled the booking on the booking link (not confirmed yet): Trip postponed")
    end
  end

  it "turns a confirmed trip into a request with the fee worked out now, which Convoy OS sees as asked on the booking link" do
    b = booking(confirmed: true)
    travel_to Time.zone.local(2026, 11, 3, 15, 0) # less than 48 hours before: 50%
    page(b)
    choice = json.dig(:data, :cancel, :choices, 0)
    expect(choice).to include(request: true, action: "Send Cancellation Request")
    cancel(b)
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(state: "cxreq")
    expect(json[:meta][:request_id]).to be_present
    expect(json.dig(:data, :days, 0, :trips, 0, :status)).to eq("cancel_requested")
    request = within_tenant(company) { b.cancellations.sole }
    expect(request).to have_attributes(source: "link", kind: "request", status: "open")
    expect(request.policy_fee.to_d).to eq(choice[:total_fee].to_d)

    sign_in_as(staff)
    get api_v1_booking_path(b)
    expect(json.dig(:data, :cancellation, :request_waiting, :text)).to include("on the booking link")
    expect(json.dig(:data, :cancellation, :log, 0, :source_label)).to eq("booking link")
  end

  it "accepts every trip the company changed, recorded as Booking Link" do
    b = booking(client: true)
    within_tenant(company) do
      t = b.trips.first
      t.mark_changed!
      t.changes_made.create!(company_id: company.id, items: [ "Pick-up: 10:00 to 09:30" ])
    end
    page(b)
    expect(json[:data]).to include(state: "changed", can_accept: true)
    expect(json.dig(:data, :changes, 0)).to include(start_time: "10:00", items: [ "Pick-up: 10:00 to 09:30" ])
    post api_v1_public_booking_link_accept_path(b.code), params: { last4: "8842" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(state: "received", can_accept: false)
    within_tenant(company) { expect(b.trips.first.reload).to have_attributes(status: "pending", acknowledged_how: "Booking Link", acknowledged_by_name: "Rachel Tan") }
    post api_v1_public_booking_link_accept_path(b.code), params: { last4: "8842" }, as: :json
    expect(json.dig(:error, :code)).to eq("no_changes")
  end

  it "is over after the last trip's day: the booker is told whom to contact, passengers only the date" do
    b = booking
    travel_to Time.zone.local(2026, 11, 4, 23, 59)
    page(b)
    expect(response).to have_http_status(:ok)
    travel_to Time.zone.local(2026, 11, 5, 0, 1)
    page(b)
    expect(response).to have_http_status(:gone)
    expect(json[:error]).to include(code: "over", message: "This booking is over. Last trip: 04/11/2026. Questions? Contact SimpleDrive on +65 6123 4567.")
    expect(json.dig(:error, :details)).to include(last_day: "2026-11-04", company: { name: "SimpleDrive", phone: "+65 6123 4567", email: "ops@simpledrive.sg" })
    get api_v1_public_booking_view_link_path(b.view_code)
    expect(json.dig(:error, :details)).to eq(last_day: "2026-11-04")
    cancel(b)
    expect(response).to have_http_status(:gone)
  end

  it "puts the Booking ID and both links on the Convoy OS booking" do
    b = booking(client: true)
    sign_in_as(staff)
    get api_v1_booking_path(b)
    expect(json[:data]).to include(code: b.code, booking_url: b.booking_url, view_url: b.view_url)
  end

  describe "limits (production only)" do
    around do |ex|
      old = Rack::Attack.cache.store
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      ex.run
    ensure
      Rack::Attack.cache.store = old
    end

    before do
      allow(Rack::Attack).to receive(:public_booking_limits?).and_return(true)
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    end

    it "stop an IP after 20 unknown IDs in the hour, and throttle pages and actions per IP" do
      b = booking
      20.times { |i| get api_v1_public_booking_link_path(format("ZZZZZ%03d", i).tr("01", "AB")) }
      expect(response).to have_http_status(:not_found)
      page(b)
      expect(response).to have_http_status(:too_many_requests)
      expect(json.dig(:error, :code)).to eq("too_many_requests")
      expect(response.headers["Retry-After"]).to be_present
      page(b).then { nil }
      get api_v1_public_booking_link_path(b.code), headers: { "REMOTE_ADDR" => "10.1.0.1" }
      expect(response).to have_http_status(:ok)

      10.times { post api_v1_public_booking_link_accept_path(b.code), params: { last4: "" }, as: :json, headers: { "REMOTE_ADDR" => "10.2.0.1" } }
      expect(response).to have_http_status(:unprocessable_content)
      post api_v1_public_booking_link_accept_path(b.code), params: { last4: "" }, as: :json, headers: { "REMOTE_ADDR" => "10.2.0.1" }
      expect(response).to have_http_status(:too_many_requests)

      60.times { get api_v1_public_booking_view_link_path(b.view_code), headers: { "REMOTE_ADDR" => "10.3.0.1" } }
      expect(response).to have_http_status(:ok)
      get api_v1_public_booking_view_link_path(b.view_code), headers: { "REMOTE_ADDR" => "10.3.0.1" }
      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
