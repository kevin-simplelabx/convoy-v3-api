require "rails_helper"

# Public Booking Form page (V7-E2): the page by short name (old ones redirect, closed form, no client data), the estimate
# on the form's card, Send Request (public booking with no client, files, bell, requester email, the page's limits),
# the signed-in preview, and the production throttles per IP and per short name.
RSpec.describe "Public Booking Form page" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive Pte Ltd", short_name: "SimpleDrive", ops_email: "ops@simpledrive.sg") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy", email: "amy@simpledrive.sg") }
  let!(:f) do
    within_tenant(company) do
      van = create(:vehicle_type, name: "13-seater", seats: 13)
      bus = create(:vehicle_type, name: "Coach", seats: 40)
      limo = create(:vehicle_type, name: "Limousine", seats: 4)
      params = RateCards::Standard.params(name: "Standard Rates", types: [ van ])
      RateCards::Save.call(card: RateCard.new, params:)
      form_card = RateCards::Save.call(card: RateCard.new, params: params.merge(name: "Web Rates", default_card: false,
                                                                                periods: params[:periods].map { |p| p.merge(rates: p[:rates].map { it.merge(trip_rate: 150) }) }))
      client = create(:client, name: "Acme Secret Client")
      PublicBookingForms::Save.call(params: { enabled: true, slug: "simpledrive", rate_card_id: form_card.id, vehicle_type_ids: [ van.id, bus.id ] }, user: staff)
      { van:, bus:, limo:, client: }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  def form = within_tenant(company) { PublicBookingForm.sole }

  def trip(**over)
    { kind: "one_way", start_time: "09:00", pax: 8, points: [ { name: "Changi Airport T3", lat: 1.3564, lng: 103.9873, use: "pu" },
                                                              { name: "Raffles Hotel", lat: 1.2949, lng: 103.8545, use: "do" } ],
      vehicles: [ { vehicle_type_id: f[:van].id, count: 1 } ] }.merge(over)
  end

  def body(days: [ { date: "2026-11-10", trips: [ trip ] } ], **over)
    { coordinator_name: "Grace Koh", coordinator_org: "Koh & Partners", coordinator_email: "grace@example.com",
      coordinator_phone: "+65 9111 2233", po_number: "PO-77", cost_centre: "CC-1", notes: "Two child seats", days: }.merge(over)
  end

  def send_request(payload = body, files: nil, **opts)
    if files
      post api_v1_public_booking_page_requests_path("simpledrive", **opts), params: { booking: payload.to_json, files: }
    else
      post api_v1_public_booking_page_requests_path("simpledrive", **opts), params: { booking: payload }, as: :json
    end
  end

  describe "GET the page" do
    it "shows the company, the types offered, the estimate switch and the limits, and nothing about clients" do
      get api_v1_public_booking_page_path("SimpleDrive")
      expect(response).to have_http_status(:ok), response.body
      data = json[:data]
      expect(data).to include(slug: "simpledrive", enabled: true, preview: false, closed: nil, show_estimate: true,
                              company: include(name: "SimpleDrive", initials: "SD", logo: nil, time_format: "12"))
      expect(data[:vehicle_types].map { it.slice(:name, :priced) }).to eq([ { name: "13-seater", priced: true }, { name: "Coach", priced: false } ])
      expect(data[:limits]).to include(max_days: 10, max_days_after_first: 9, max_trips_a_day: 10, max_stops: 5, max_files: 5, max_file_mb: 5)
      expect(data[:luggage_sizes].first).to eq(key: "luggage_cabin", label: "Cabin", size: "About 20 in")
      expect(response.body).not_to include("Acme", "Web Rates", "trip_rate")
    end

    it "sends an old short name to the new one, and answers 404 for one nobody has" do
      within_tenant(company) { PublicBookingForms::Save.call(params: { slug: "simpledrivesg" }, user: staff) }
      get api_v1_public_booking_page_path("simpledrive")
      expect(json).to eq(data: { redirect_to: "simpledrivesg" })

      get api_v1_public_booking_page_path("nobody")
      expect(response).to have_http_status(:not_found)
      expect(json.dig(:error, :code)).to eq("not_found")
    end

    it "says a closed form is closed, without its types; the company's signed-in preview still shows it" do
      within_tenant(company) { PublicBookingForms::Save.call(params: { enabled: false }, user: staff) }
      get api_v1_public_booking_page_path("simpledrive", preview: 1)
      expect(json[:data]).to include(enabled: false, preview: false, closed: { title: "Online booking is closed", text: "Please contact SimpleDrive directly." })
      expect(json[:data]).not_to have_key(:vehicle_types)

      sign_in_as(staff)
      get api_v1_public_booking_page_path("simpledrive", preview: 1)
      expect(json[:data]).to include(enabled: false, preview: true, closed: nil,
                                     preview_text: "Preview. Requests sent from here are not saved. The form is closed to the public until you turn it on.")
      expect(json[:data][:vehicle_types].size).to eq(2)

      other = create(:user, :admin, company: create(:company, code: "OT"))
      sign_in_as(other)
      get api_v1_public_booking_page_path("simpledrive", preview: 1)
      expect(json[:data]).to include(preview: false, closed: be_present)
    end
  end

  describe "POST estimate" do
    it "prices each trip on the form's card; a type with no price leaves the trip to the company" do
      days = [ { date: "2026-11-10", trips: [ trip, trip(vehicles: [ { vehicle_type_id: f[:bus].id, count: 1 } ]) ] } ]
      post api_v1_public_booking_page_estimate_path("simpledrive"), params: { days: }, as: :json
      expect(response).to have_http_status(:ok), response.body
      expect(json[:data]).to eq(trips: [ { day: 0, trip: 0, priced: true, amount: "150.00", amount_with_gst: nil, distance_note: nil },
                                         { day: 0, trip: 1, priced: false, amount: nil, amount_with_gst: nil, distance_note: nil } ],
                                total: "150.00", gst_on: false, total_with_gst: nil, all_priced: false,
                                note: "Not every trip has a price yet. This is an estimate. SimpleDrive confirms the final price before the trip.")
    end

    it "ignores types the form doesn't offer, and is refused when the estimate is hidden or the form closed" do
      post api_v1_public_booking_page_estimate_path("simpledrive"), params: { days: [ { date: "2026-11-10", trips: [ trip(vehicles: [ { vehicle_type_id: f[:limo].id, count: 1 } ]) ] } ] }, as: :json
      expect(json.dig(:data, :trips, 0)).to include(priced: false, amount: nil)

      within_tenant(company) { PublicBookingForms::Save.call(params: { show_estimate: false }, user: staff) }
      post api_v1_public_booking_page_estimate_path("simpledrive"), params: { days: [] }, as: :json
      expect(json.dig(:error, :code)).to eq("estimate_hidden")

      within_tenant(company) { PublicBookingForms::Save.call(params: { show_estimate: true, enabled: false }, user: staff) }
      post api_v1_public_booking_page_estimate_path("simpledrive"), params: { days: [] }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :code)).to eq("form_closed")
    end
  end

  describe "POST requests" do
    around { |ex| perform_enqueued_jobs { ex.run } }

    it "saves a public booking with no client, priced on the form's card, with files, a bell line and the requester's copy" do
      ret = trip(kind: "two_way", return_time: "18:00", luggage_on: true, luggage_cabin: 2, luggage_oversized: 1,
                 points: [ { name: "One-North", lat: 1.2997, lng: 103.7873, use: "pu", note: "Lobby B", vias: [ { lat: 1.30, lng: 103.80 } ] },
                           { name: "Gardens by the Bay", lat: 1.2816, lng: 103.8636, use: "do" } ])
      air = trip(kind: "airport", airport_direction: "arrival", flight_number: "sq 321", terminal: "T3", meet_and_greet: true,
                 signboard_name: "Koh", contact_name: "Ben Lim", contact_phone: "+65 9222 3344")
      days = [ { date: "2026-11-12", trips: [ air ] }, { date: "2026-11-10", trips: [ trip, ret ] } ]
      files = [ fixture_file_upload("sample.pdf", "application/pdf"), fixture_file_upload("photo.png", "image/png") ]
      send_request(body(days:), files:)
      expect(response).to have_http_status(:created), response.body
      booking = within_tenant(company) { Booking.sole }
      # V8-B1: the Booking ID and both links for "View My Booking".
      expect(json[:data]).to eq(reference: "SD26000001", code: booking.code, booking_url: "https://convoy.sg/booking/#{booking.code}",
                                view_url: "https://convoy.sg/view/#{booking.view_code}", email: "grace@example.com",
                                sent_text: "SimpleDrive will check your request and reply to grace@example.com.")
      within_tenant(company) do
        expect(booking).to have_attributes(source: "public", client_id: nil, coordinator_org: "Koh & Partners", po_number: "PO-77",
                                           cost_centre: "CC-1", notes: "Two child seats", estimate_amount: 600.to_d)
        expect(booking.days.map { it.date.iso8601 }).to eq(%w[2026-11-10 2026-11-12])
        expect(booking.attachments.size).to eq(2)
        a, r, o = booking.trips.sort_by { [ it.date, it.position ] }.then { [ it[2], it[1], it[0] ] }
        expect(o).to have_attributes(contact_name: "Grace Koh", contact_phone: "+6591112233", estimate_amount: 150.to_d)
        expect(r.estimate_amount).to eq(300) # out + back
        expect(r).to have_attributes(kind: "two_way", luggage_cabin: 2, luggage_oversized: 1)
        expect(r.out_points.first).to have_attributes(note: "Lobby B", vias: [ { lat: 1.3, lng: 103.8 } ])
        expect(a).to have_attributes(flight_number: "SQ 321", meet_and_greet: true, contact_name: "Ben Lim")
        expect(BookingEvent.sole).to have_attributes(kind: "new_booking", message: "New booking request from Grace Koh (Koh & Partners) on the public form")
      end

      # E9 received replaces E16 (V8-B4): the Booking ID, every trip with its estimate, the booking links, the app block.
      mail = ActionMailer::Base.deliveries.find { it.to == [ "grace@example.com" ] }
      expect(mail.subject).to eq("Booking #{booking.code} received")
      expect(mail[:from].display_names).to eq([ "SimpleDrive Pte Ltd via Convoy" ])
      expect(mail.text_part.body.to_s).to include("Hi Grace Koh", "Booking ID: #{booking.code}", "From: Changi Airport T3", "To: Raffles Hotel",
                                                  "Return Time:", "Estimate: S$150.00", "Estimate: S$300.00",
                                                  "Edit Link: https://convoy.sg/booking/#{booking.code}", "https://convoy.sg/view/#{booking.view_code}",
                                                  "https://app.convoy.sg/bookings/add?code=#{booking.code}")
      expect(within_tenant(company) { BookingEmailDelivery.pluck(:kind, :variant, :recipient_email) }).to eq([ %w[e9 received grace@example.com] ])

      sign_in_as(staff)
      get api_v1_booking_path(booking.id)
      expect(json.dig(:data, :client_name)).to eq("Koh & Partners (public form)")
    end

    it "checks what the page checks, with the day and trip named" do
      bad = {
        body(days: [ { date: "2026-11-01", trips: [ trip ] } ]) => [ "Day 1: pick a date from today. 01/11/2026 has passed", "days[0].date" ],
        body(days: [ { date: "2026-11-10", trips: [ trip ] }, { date: "2026-11-10", trips: [ trip ] } ]) => [ "Day 2 has the same date as another day (10/11/2026). Put their trips under one day", "days[1].date" ],
        body(days: [ { date: "2026-11-03", trips: [ trip ] }, { date: "2026-11-13", trips: [ trip ] } ]) => [ "Send a second request for the later dates", "days" ],
        body(days: [ { date: "2026-11-10", trips: Array.new(11) { trip } } ]) => [ "Day 1 has 11 trips, and a day takes up to 10", "days[0].trips" ],
        body(days: [ { date: "2026-11-10", trips: [ trip(pax: 0) ] } ]) => [ "Enter how many passengers, a number above 0", "days[0].trips[0].pax" ],
        body(days: [ { date: "2026-11-03", trips: [ trip ] }, { date: "2026-11-04", trips: [ trip, trip(vehicles: []) ] } ]) => [ "Day 2, Trip 2: pick a vehicle and how many you need", "days[1].trips[1].vehicles" ],
        body(days: [ { date: "2026-11-10", trips: [ trip(vehicles: [ { vehicle_type_id: f[:limo].id, count: 1 } ]) ] } ]) => [ "Pick a vehicle from the list", "days[0].trips[0].vehicles" ],
        body(days: [ { date: "2026-11-10", trips: [ trip(vehicles: [ { vehicle_type_id: f[:van].id, count: 11 } ]) ] } ]) => [ "Ask for up to 10 of each vehicle", "days[0].trips[0].vehicles" ],
        body(coordinator_phone: "12") => [ "Enter your mobile number with at least 7 digits", "coordinator_phone" ],
        body(coordinator_email: "grace@") => [ "Enter your email like name@example.com", "coordinator_email" ],
        body(notes: "x" * 2001) => [ "Notes: up to 2000 characters", nil ]
      }
      bad.each do |payload, (message, field)|
        send_request(payload)
        expect(response).to have_http_status(:unprocessable_content), "#{message}: #{response.body}"
        expect(json.dig(:error, :message)).to include(message)
        expect(error_fields.first[:field]).to eq(field) if field
      end
      within_tenant(company) { expect(Booking.count).to eq(0) }
    end

    it "takes up to 5 files of 5 MB that really are documents" do
      pdf = -> { fixture_file_upload("sample.pdf", "application/pdf") }
      send_request(files: Array.new(6) { pdf.call })
      expect(json.dig(:error, :message)).to eq("You attached 6 files, and a request takes up to 5. Remove some files")

      big = Rack::Test::UploadedFile.new(StringIO.new("%PDF-1.4\n#{'x' * 5.megabytes}"), "application/pdf", original_filename: "big.pdf")
      send_request(files: [ big ])
      expect(json.dig(:error, :message)).to eq("big.pdf is over 5 MB. Attach a smaller file")

      page = Rack::Test::UploadedFile.new(StringIO.new("<html><script>alert(1)</script></html>"), "application/pdf", original_filename: "itinerary.pdf")
      send_request(files: [ page ])
      expect(json.dig(:error, :message)).to eq("itinerary.pdf cannot be attached. Send a PDF, picture, spreadsheet, Word or text file")
      within_tenant(company) { expect(Booking.count).to eq(0) }
    end

    it "refuses a closed form; the company's preview checks everything and saves nothing" do
      within_tenant(company) { PublicBookingForms::Save.call(params: { enabled: false }, user: staff) }
      send_request
      expect(json.dig(:error, :code)).to eq("form_closed")

      sign_in_as(staff)
      send_request(body(coordinator_email: "nope"), preview: 1)
      expect(json.dig(:error, :message)).to start_with("Enter your email")
      send_request(preview: 1)
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to eq(preview: true, saved: false, reference: nil, code: nil)
      within_tenant(company) { expect([ Booking.count, BookingEvent.count ]).to eq([ 0, 0 ]) }
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "still takes a request on an old short name (a page left open)" do
      within_tenant(company) { PublicBookingForms::Save.call(params: { slug: "simpledrivesg" }, user: staff) }
      send_request
      expect(response).to have_http_status(:created), response.body
    end
  end

  describe "throttles (production only)" do
    around do |ex|
      old = Rack::Attack.cache.store
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      ex.run
    ensure
      Rack::Attack.cache.store = old
    end

    it "are off outside production" do
      7.times { send_request(body(coordinator_email: "x")) }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "limit requests per IP and per short name, and the page per IP" do
      allow(Rack::Attack).to receive(:public_booking_limits?).and_return(true)
      5.times { send_request(body(coordinator_email: "x")) }
      expect(response).to have_http_status(:unprocessable_content)
      send_request(body(coordinator_email: "x"))
      expect(response).to have_http_status(:too_many_requests)
      expect(json.dig(:error, :code)).to eq("too_many_requests")

      55.times do |i|
        post api_v1_public_booking_page_requests_path("SimpleDrive"), params: { booking: body(coordinator_email: "x") }, as: :json,
                                                                    headers: { "REMOTE_ADDR" => "10.9.#{i}.1" }
      end
      post api_v1_public_booking_page_requests_path("simpledrive"), params: { booking: body(coordinator_email: "x") }, as: :json, headers: { "REMOTE_ADDR" => "10.8.0.1" }
      expect(response).to have_http_status(:too_many_requests)

      60.times { get api_v1_public_booking_page_path("simpledrive"), headers: { "REMOTE_ADDR" => "10.7.0.1" } }
      expect(response).to have_http_status(:ok)
      get api_v1_public_booking_page_path("simpledrive"), headers: { "REMOTE_ADDR" => "10.7.0.1" }
      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
