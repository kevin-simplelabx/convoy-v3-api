require "rails_helper"

# Convoy App › Bookings › Add a Booking (V8-B3): preview and add someone's booking by its Booking ID (pasted link, small
# letters, dashes), the ID alone when the account's mobile booked it, else the last 4 digits with the booking link's lock;
# view_only / not_found / already_added / over; the added booking in the Personal account of its company (linked, Share
# View-Only Link, no Book Again, no approval steps), cancel and accept from the app, isolation, unknown IDs limited.
RSpec.describe "Convoy App Add a Booking" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive", ops_phone: "+65 6123 4567") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy") }
  let!(:f) do
    within_tenant(company) do
      van = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ van ]))
      { van:, client: create(:client, name: "Tan Family") }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  def trip(start = "10:00") = { kind: "one_way", start_time: start, pax: 10, contact_name: "Ben Lim", contact_phone: "+65 9444 5566",
                                points: [ { name: "Bishan MRT, Exit A", use: "pu" }, { name: "Gardens by the Bay", use: "do" } ],
                                vehicles: [ { vehicle_type_id: f[:van].id, count: 1 } ] }

  # A public-form request by Rachel Tan (mobile …8842); client: the office picked one; confirmed: approved.
  def booking(client: false, confirmed: false, phone: "+65 9123 8842", days: [ { date: "2026-11-04", trips: [ trip ] }, { date: "2026-11-05", trips: [ trip("19:30") ] } ])
    within_tenant(company) do
      b = Bookings::Save.call(booking: Booking.new, actor: nil, source: "public",
                              params: { coordinator_name: "Rachel Tan", coordinator_org: "Bishan Hikers", coordinator_email: "rachel.tan@example.com",
                                        coordinator_phone: phone, days: })
      b.reload.update!(client: f[:client]) if client || confirmed
      b.trips.reload.each { Bookings::Approve.call(trip: it, user: staff, trip_value: 1) } if confirmed
      b.reload
    end
  end

  def person(mobile: "9188 2045", name: %w[Rachel Tan])
    account, token = app_user(mobile:, name:)
    { account:, h: app_as(token), key: "personal-#{company.id}" }
  end

  def preview(who, code) = get("/api/v1/app/bookings/link/preview", params: { code: }, headers: who[:h]) && json
  def add(who, code, last4 = nil) = post("/api/v1/app/bookings/link", params: { code:, last4: }.compact, headers: who[:h], as: :json) && json

  it "adds a booking by a pasted link with the ID alone when the account's mobile booked it, in the Personal account of its company" do
    b = booking
    me = person(mobile: "9123 8842")
    link = "https://convoy.sg/booking/#{b.code.downcase.insert(4, '-')}"
    preview(me, link)
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(code: b.code, route: "Bishan MRT to Gardens by the Bay", first_date: "2026-11-04", days_count: 2, trips_count: 2,
                                   status: "pending", status_label: "Pending", last4_needed: false, locked: false)
    expect(json.dig(:data, :company, :name)).to eq("SimpleDrive")

    add(me, link)
    expect(response).to have_http_status(:created), response.body
    data = json[:data]
    expect(data).to include(id: b.id, code: b.code, linked: true, view_url: "https://convoy.sg/view/#{b.view_code}", account: me[:key], note: "Sent to SimpleDrive | waiting for confirmation")
    expect(data[:actions]).to include(book_again: false, cancel: true)
    expect(data[:rows].find { it[:key] == "bill_to" }).to include(value: "Bishan Hikers")
    expect(data[:timeline].map { it[:name] }).to include("Approval")
    within_tenant(company) { expect(AppBookingLink.where(app_account: me[:account], booking: b).count).to eq(1) }

    # The company takes no Personal bookings: its Personal account is there for the added booking, but New Booking is refused.
    get "/api/v1/app/bookings/accounts", headers: me[:h]
    expect(json.dig(:data, :accounts)).to contain_exactly(include(key: me[:key], kind: "personal", can_book: false))
    get "/api/v1/app/bookings/form", params: { account: me[:key] }, headers: me[:h]
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("cannot_book")

    get "/api/v1/app/bookings", params: { account: me[:key], tab: "pending" }, headers: me[:h]
    expect(json[:data].map { it[:id] }).to eq([ b.id ])
    expect(json.dig(:data, 0, :linked)).to be(true)
    get "/api/v1/app/bookings/#{b.id}", headers: me[:h]
    expect(response).to have_http_status(:ok)

    # Adding again, and the web link still works.
    add(me, b.code)
    expect(json.dig(:error, :code)).to eq("already_added")
    expect(json.dig(:error, :fields, 0)).to include(field: "code", message: "This booking is already in your list")
    get api_v1_public_booking_link_path(b.code)
    expect(response).to have_http_status(:ok)

    # Another person never sees it.
    other = person(mobile: "9177 3301", name: %w[David Tan])
    get "/api/v1/app/bookings/#{b.id}", headers: other[:h]
    expect(response).to have_http_status(:not_found)
  end

  it "asks another mobile for the last 4 digits, with the booking link's lock shared both ways" do
    b = booking
    me = person
    expect(preview(me, b.code)[:data]).to include(last4_needed: true)
    add(me, b.code)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "last4_needed")
    add(me, b.code, "1111")
    expect(json[:error]).to include(code: "last4_wrong", details: { tries_left: 4 })
    3.times { add(me, b.code, "1111") }
    add(me, b.code, "1111")
    expect(json[:error]).to include(code: "link_locked")
    expect(json.dig(:error, :message)).to start_with("Too many wrong tries. Adding this booking is locked until 10:00")
    expect(preview(me, b.code)[:data]).to include(locked: true)
    add(me, b.code, "8842")
    expect(json.dig(:error, :code)).to eq("link_locked")
    post api_v1_public_booking_link_cancel_path(b.code), params: { scope: "booking", last4: "8842" }, as: :json
    expect(json.dig(:error, :code)).to eq("link_locked")

    travel 61.minutes
    add(me, b.code, "8842")
    expect(response).to have_http_status(:created), response.body
    expect(json[:data]).to include(linked: true)
  end

  it "refuses a view-only ID, an unknown or short ID, a booking that is over and the person's own booking" do
    b = booking
    me = person
    add(me, b.view_code)
    expect(json[:error]).to include(code: "view_only", message: "This ID is view only. Ask for the Booking ID")
    preview(me, "ZZZZZZZZ")
    expect(json[:error]).to include(code: "not_found")
    preview(me, "K7MP")
    expect(json[:error]).to include(code: "invalid_code", message: "The Booking ID has 8 letters and numbers")

    travel_to Time.zone.local(2026, 11, 6, 0, 1)
    add(me, b.code, "8842")
    expect(json[:error]).to include(code: "over")

    # A booking the person made in the app is already in their list.
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    own = booking
    within_tenant(company) do
      company.update!(accepts_personal_bookings: true)
      client = Client.create!(kind: "individual", name: "Rachel Tan", phone: "+65 9188 2045", app_account_id: me[:account].id, contact_name: "Rachel Tan")
      own.update_columns(client_id: client.id, payer: "self") # rubocop:disable Rails/SkipsModelValidations
    end
    add(me, own.code)
    expect(json[:error]).to include(code: "already_added")
  end

  it "limits unknown IDs per account when the public limits are on" do
    me = person
    allow(Rack::Attack).to receive(:public_booking_limits?).and_return(true)
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    20.times { preview(me, "ZZZZZZZZ") }
    preview(me, "ZZZZZZZZ")
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"]).to be_present
  end

  it "cancels a public request with no client at once and accepts changes, as the person, from the app" do
    b = booking
    me = person(mobile: "9123 8842")
    add(me, b.code)
    get "/api/v1/app/bookings/#{b.id}/cancel", headers: me[:h]
    expect(response).to have_http_status(:ok), response.body
    expect(json.dig(:data, :scopes, 0)).to include(key: "booking", confirmed: false)
    last = within_tenant(company) { b.days.last.id }
    post "/api/v1/app/bookings/#{b.id}/cancel", params: { scope: "day-#{last}", reason: BookingCancellation::REASONS.first }, headers: me[:h], as: :json
    expect(response).to have_http_status(:ok), response.body
    within_tenant(company) do
      expect(b.trips.last.reload.status).to eq("cancelled")
      expect(BookingCancellation.last).to have_attributes(source: "app", cancelled_by_app_account_id: me[:account].id)
    end

    c = booking(client: true)
    within_tenant(company) do
      t = c.trips.first
      t.mark_changed!
      t.changes_made.create!(company_id: company.id, items: [ "Pick-up: 10:00 to 09:30" ])
    end
    add(me, c.code)
    expect(json[:data]).to include(status: "changed", linked: true)
    post "/api/v1/app/bookings/#{c.id}/accept_changes", headers: me[:h], as: :json
    expect(response).to have_http_status(:ok), response.body
    within_tenant(company) { expect(c.trips.first.reload).to have_attributes(acknowledged_how: "Convoy App", acknowledged_by_name: "Rachel Tan") }
  end
end
