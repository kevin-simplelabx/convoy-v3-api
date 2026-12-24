require "rails_helper"

# V8-B5: one booking price from the rate card at every entry point. A 23-seater on Standard Rates is S$80 off peak,
# S$90 peak, S$100 night and S$95 on a weekend or public holiday, one way; a return leg is priced at its own time.
# Convoy OS (Bookings::Estimate), the Client Portal, the Convoy App (form + submit) and the public Booking Form
# (estimate + requests) give the same answer, with GST when the company charges it on top, and a "plus distance"
# note when the card charges by distance and the km are not known. An approved trip keeps its price.
RSpec.describe "Booking prices from the rate card" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive", short_name: "SimpleDrive", accepts_personal_bookings: true) }
  let(:staff) { create(:user, :admin, company:) }
  # [date, start time, expected one-way price]: off peak, peak, night, Saturday, public holiday (a Wednesday).
  let(:cases) do
    [ [ "2026-11-09", "09:00", 80 ], [ "2026-11-09", "06:00", 90 ], [ "2026-11-09", "22:00", 100 ],
      [ "2026-11-14", "09:00", 95 ], [ "2026-11-11", "09:00", 95 ] ]
  end
  let!(:f) do
    within_tenant(company) do
      coach = create(:vehicle_type, name: "23-seater", seats: 23)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ coach ]))
      acme = create(:client, name: "Acme")
      PublicBookingForms::Save.call(params: { enabled: true, slug: "simpledrive", vehicle_type_ids: [ coach.id ] }, user: staff)
      PublicHoliday.create!(date: "2026-11-11", name: "Test Holiday")
      { coach:, acme:, portal: portal_user(acme, email: "amy@acme.com", role: "adm") }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) } # Monday

  def pt(name, use) = { name:, use:, lat: 1.3, lng: 103.8 }
  def trip(start, vehicle: f[:coach], **extra)
    { kind: "one_way", start_time: start, pax: 20, points: [ pt("Changi", "pu"), pt("Marina", "do") ],
      vehicles: [ { vehicle_type_id: vehicle.id, count: 1 } ] }.merge(extra)
  end
  def days(rows) = rows.map { |date, start, *| { date:, trips: [ trip(start) ] } }
  def card = within_tenant(company) { RateCard.find_by!(name: "Standard Rates") }
  def gst_on = within_tenant(company) { FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl") }

  def os_estimate(date, **trip_params)
    within_tenant(company) do
      trip = Bookings::TripBuilder.call(BookingTrip.new, trip_params)
      Bookings::Estimate.call(client: f[:acme], trip:, date: Date.iso8601(date)).amount
    end
  end

  def portal_estimate(days)
    post estimate_api_v1_portal_bookings_path, params: { booking: { coordinator_name: "Amy", days: } }, headers: as(portal_token(f[:portal])), as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def public_estimate(days)
    post api_v1_public_booking_page_estimate_path("simpledrive"), params: { days: }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def app_person
    account, token = app_user(mobile: "9188 2045", name: %w[Rachel Tan])
    { account:, h: app_as(token), key: "personal-#{company.id}" }
  end

  def app_estimate(who, days)
    post "/api/v1/app/bookings/estimate", params: { account: who[:key], payer: "self", booking: { days: } }, headers: who[:h], as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  it "gives the note's prices in Convoy OS, the Portal, the Convoy App and the public form" do
    list = days(cases)
    expected = cases.map(&:last)

    expect(cases.map { |date, start, _| os_estimate(date, **trip(start)) }).to eq(expected)
    expect(portal_estimate(list)[:trips].map { it[:amount].to_i }).to eq(expected)
    expect(public_estimate(list)[:trips].map { it[:amount].to_i }).to eq(expected)
    expect(app_estimate(app_person, list)[:trips].map { it[:amount].to_i }).to eq(expected)
  end

  it "saves the same price when the Convoy App sends a Personal booking (Saturday = S$95)" do
    who = app_person
    post "/api/v1/app/bookings", params: { account: who[:key], payer: "self", method: "card", agree: true, contact: { me: true },
                                           booking: { days: days([ cases[3] ]) }, receipt: { name: "Tan Family", uen: "201912345K", address: "1 Raffles Place" } },
                                 headers: who[:h], as: :json
    expect(response).to have_http_status(:created), json.inspect
    within_tenant(company) { expect(Booking.find(json.dig(:data, :id)).trips.first.estimate_amount).to eq(95) }
  end

  it "prices a return leg at its own time, in every entry point" do
    two_way = [ { date: "2026-11-09", trips: [ trip("09:00", kind: "two_way", return_time: "22:00", back_points: [ pt("Marina", "pu"), pt("Changi", "do") ]) ] } ] # 80 + 100

    expect(os_estimate("2026-11-09", **trip("09:00", kind: "two_way", return_time: "22:00", back_points: [ pt("Marina", "pu"), pt("Changi", "do") ]))).to eq(180)
    expect(portal_estimate(two_way)[:trips].first[:amount].to_i).to eq(180)
    expect(public_estimate(two_way)[:trips].first[:amount].to_i).to eq(180)
    expect(app_estimate(app_person, two_way)[:trips].first[:amount].to_i).to eq(180)
  end

  it "shows the price with GST in the answers when the company charges GST on top" do
    gst_on
    list = days([ cases.first ])

    expect(portal_estimate(list)).to include(gst_on: true, total_with_gst: "87.20")
    expect(portal_estimate(list)[:trips].first).to include(amount_with_gst: "87.20")
    expect(public_estimate(list)).to include(total: "80.00", total_with_gst: "87.20", gst_on: true)
    expect(public_estimate(list)[:trips].first).to include(amount: "80.00", amount_with_gst: "87.20")
    expect(app_estimate(app_person, list)).to include(gst_on: true, total_with_gst: "87.20")
  end

  it "has no GST amounts when the company does not charge it" do
    expect(portal_estimate(days([ cases.first ]))).to include(gst_on: false, total_with_gst: nil)
    expect(public_estimate(days([ cases.first ]))).to include(gst_on: false, total_with_gst: nil)
  end

  context "with a card that charges by distance" do
    before { within_tenant(company) { RateCards::Save.call(card:, params: RateCards::Standard.params(name: "Standard Rates", types: [ f[:coach] ]).merge(distance_pricing: true)) } }

    it "adds the road km sent with the trip in every entry point, and says 'plus distance' when they are not known" do
      far = days([ cases.first ]).tap { it.first[:trips].first[:distance_km] = 30 } # 20 - 40 km band: 25 + 1.0 * 10 = S$35 on a 23-seater
      near = days([ cases.first ])
      extra = (os_estimate("2026-11-09", **trip("09:00", distance_km: 30)) - 80).to_i
      expect(extra).to be_positive

      [ portal_estimate(far)[:trips], public_estimate(far)[:trips], app_estimate(app_person, far)[:trips] ].each do |trips|
        expect(trips.first[:amount].to_d).to eq(80 + extra)
      end
      [ portal_estimate(near), public_estimate(near), app_estimate(app_person, near) ].each do |answer|
        expect(answer[:trips].first[:amount].to_d).to eq(80)
        expect(answer[:trips].first[:distance_note]).to eq("plus distance")
      end
      expect(portal_estimate(far)[:trips].first[:distance_note]).to be_nil
    end
  end

  it "says 'plus distance' on the booking link page while a trip waiting has no km" do
    within_tenant(company) { RateCards::Save.call(card:, params: RateCards::Standard.params(name: "Standard Rates", types: [ f[:coach] ]).merge(distance_pricing: true)) }
    post api_v1_public_booking_page_requests_path("simpledrive"), as: :json,
         params: { booking: { coordinator_name: "Grace", coordinator_email: "grace@example.com", coordinator_phone: "+65 9111 2233", days: days([ cases.first ]) } }
    expect(response).to have_http_status(:created), json.inspect
    get api_v1_public_booking_link_path(within_tenant(company) { Booking.last.code.downcase })
    expect(json.dig(:data, :price)).to include(estimated: true, distance_note: "plus distance")
  end

  it "uses the card picked on the public form and saves the distance with the request" do
    within_tenant(company) do
      params = RateCards::Standard.params(name: "Web Rates", types: [ f[:coach] ], base: 100).merge(default_card: false, distance_pricing: true)
      web = RateCards::Save.call(card: RateCard.new, params:)
      PublicBookingForms::Save.call(params: { rate_card_id: web.id }, user: staff)
    end
    sent = days([ cases.first ]).tap { it.first[:trips].first[:distance_km] = 30 }
    expect(public_estimate(sent)[:trips].first[:amount].to_d).to be > 125 # Web Rates: 100 + 25 + distance

    post api_v1_public_booking_page_requests_path("simpledrive"), as: :json,
         params: { booking: { coordinator_name: "Grace", coordinator_email: "grace@example.com", coordinator_phone: "+65 9111 2233", days: sent } }
    expect(response).to have_http_status(:created), json.inspect
    within_tenant(company) do
      saved = Booking.last.trips.first
      expect(saved.distance_km).to eq(30)
      expect(saved.estimate_amount.to_d).to be > 125
    end
  end

  it "keeps the price of an approved trip when the rate card changes, and prices a pending one again" do
    booking = within_tenant(company) do
      Bookings::Save.call(booking: Booking.new, actor: staff,
                          params: { client_id: f[:acme].id, coordinator_name: "Amy", days: [ { date: "2026-11-09", trips: [ trip("09:00"), trip("10:00") ] } ] })
    end
    approved, pending = within_tenant(company) { booking.trips.reload.to_a }
    expect([ approved, pending ].map { it.estimate_amount.to_i }).to eq([ 80, 80 ])
    within_tenant(company) { Bookings::Approve.call(trip: BookingTrip.find(approved.id), user: staff, trip_value: 1) }

    within_tenant(company) do
      RateCards::Save.call(card:, params: RateCards::Standard.params(name: "Standard Rates", types: [ f[:coach] ], base: 100))
      Bookings::Save.call(booking: Booking.find(booking.id), actor: staff, lock_version: Booking.find(booking.id).lock_version,
                          params: { coordinator_name: "Amy Tan", days: [ { id: approved.day.id, date: "2026-11-09", trips: [ { id: approved.id }, { id: pending.id, **trip("10:00") } ] } ] })
      expect([ approved, pending ].map { BookingTrip.find(it.id).estimate_amount.to_i }).to eq([ 80, 125 ])
    end
  end
end
