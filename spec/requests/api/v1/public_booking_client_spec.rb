require "rails_helper"

# V7-R8c: a public request has no client until the office picks one.
RSpec.describe "Bookings without a client (public requests)" do
  let(:company) { create(:company, code: "SD") }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      params = RateCards::Standard.params(name: "Standard Rates", types: [ small ])
      RateCards::Save.call(card: RateCard.new, params:)
      dear = RateCards::Save.call(card: RateCard.new, params: params.merge(name: "Acme Rates", default_card: false,
                                                                           periods: params[:periods].map { |p| p.merge(rates: p[:rates].map { it.merge(trip_rate: 500) }) }))
      client = create(:client, name: "Acme", rate_card: dear, payment_timing: "before", payment_terms_days: 14)
      Cancellations::Save.call(client:, own: true, tiers: [ { when: "hours", hours: 48, fee: "pct", value: 80 } ])
      { small:, client:, other: create(:client, name: "Other") }
    end
  end

  let(:booking) { within_tenant(company) { Bookings::Save.call(booking: Booking.new, params:, actor: nil, source: "public") } }
  let(:trip_id) { within_tenant(company) { booking.trips.first.id } }

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
    booking # sent through the form before the office looks
  end

  def params
    points = [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ]
    trip = { kind: "one_way", start_time: "09:00", pax: 8, points:, vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
    { coordinator_name: "Grace Koh", coordinator_org: "Koh Partners", coordinator_email: "grace@example.com", days: [ { date: "2026-11-10", trips: [ trip ] } ] }
  end

  # The whole booking as Edit Booking sends it back.
  def edit(client_id)
    day, trip_row = within_tenant(company) { [ booking.days.reload.first, booking.trips.reload.first ] }
    body = params.merge(client_id:)
    body[:days][0].merge!(id: day.id)
    body[:days][0][:trips][0].merge!(id: trip_row.id)
    patch api_v1_booking_path(booking.id), params: { booking: body }, as: :json
  end

  it "allows no client only for a public request" do
    expect(booking).to have_attributes(client_id: nil, source: "public", payment_timing: nil)
    within_tenant(company) do
      expect(Booking.new(source: "console", number: "X", coordinator_name: "A")).to be_invalid
      expect { booking.update_columns(source: "console") }.to raise_error(ActiveRecord::StatementInvalid, /bookings_client_or_public/)
    end
  end

  it "lists, searches and shows it with no client and nothing to bill or cancel" do
    get api_v1_bookings_path, params: { q: "Koh Partners" }
    expect(json[:data].sole).to include(client: nil, client_name: "Koh Partners (public form)", source: "public")
    expect(json.dig(:data, 0, :payment)).to include(key: "not_invoiced")

    get api_v1_booking_path(booking.id)
    expect(response).to have_http_status(:ok), response.body
    expect(json.dig(:data, :payment)).to include(timing: nil, timing_label: nil, terms_days: nil, can_issue_invoice: false, sub: "Pick the client first")
    expect(json.dig(:data, :cancellation)).to include(can_cancel_booking: false, cancel_trip_ids: [])
  end

  it "refuses approve and cancel with client_required, and declines" do
    post approve_api_v1_booking_trip_path(trip_id), params: { trip_value: 100 }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("client_required")

    get preview_api_v1_booking_cancellations_path(booking.id), params: { scope: "booking" }
    expect(json.dig(:error, :code)).to eq("client_required")
    post api_v1_booking_cancellations_path(booking.id), params: { scope: "booking", requested_by_name: "Grace", how: "phone" }, as: :json
    expect(json.dig(:error, :code)).to eq("client_required")

    patch reject_api_v1_booking_trip_path(trip_id), params: { reason: "No bus that day" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(tab: "rejected", client: nil)
  end

  it "names the requester in the bell" do
    within_tenant(company) { Bookings::Notify.call(booking:, kind: "new_booking", message: "New request (public form)") }
    get api_v1_booking_notifications_path
    expect(json.dig(:data, 0, :client_name)).to eq("Koh Partners (public form)")
  end

  it "takes the client's policy, payment timing and rates when the client is picked, then approves and locks the client" do
    quoted = booking.estimate_amount
    edit(f[:client].id)
    expect(response).to have_http_status(:ok), response.body
    expect(json.dig(:data, :client, :name)).to eq("Acme")
    expect(json.dig(:data, :days, 0, :trips, 0, :status)).to eq("pending")
    within_tenant(company) do
      booking.reload
      expect(booking).to have_attributes(source: "public", payment_timing: "before", payment_terms_days: 14)
      expect(booking.estimate_amount).to be > quoted
      expect(booking.cancellation_policy.tiers.map(&:hours)).to eq([ 48 ])
    end

    post approve_api_v1_booking_trip_path(trip_id), params: { trip_value: 100 }, as: :json
    expect(response).to have_http_status(:ok), response.body

    edit(f[:other].id)
    expect(json.dig(:error, :code)).to eq("client_locked")
    within_tenant(company) { expect(booking.reload.client).to eq(f[:client]) }
  end

  it "still needs a client to save from the office" do
    edit(nil)
    expect(json.dig(:error, :message)).to eq("Pick the client")
  end
end
