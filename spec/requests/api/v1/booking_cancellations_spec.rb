require "rails_helper"

# Cancellations (V3 F1): the company's and a client's cancellation policy, the copy each booking takes, the Client Portal
# cancelling (who may, Cancel Now vs Send Cancellation Request), Convoy OS confirming with Policy / Reduce / Waive (the
# reason stays internal), declining, cancelling for the client, Accounting Steps, and the fee on Client Invoices.
RSpec.describe "Booking cancellations" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive", ops_phone: "+65 6123 4567") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy") }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      google = create(:client, name: "Google", uen: "200817984R")
      tower = google.sites.create!(company_id: company.id, name: "Tower A")
      other = google.sites.create!(company_id: company.id, name: "Tower B")
      { small:, google:, tower:,
        mo: portal_user(google, email: "mo@google.com", role: "member", sites: [ tower ]),
        sa: portal_user(google, email: "tan@google.com", role: "sa", sites: [ tower ]),
        sa_b: portal_user(google, email: "bee@google.com", role: "sa", sites: [ other ]),
        fin: portal_user(google, email: "fin@google.com", role: "fin") }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  def trip(start = "09:00") = { kind: "one_way", start_time: start, pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
                                vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
  def portal_book(user, date:, trips: [ trip ])
    post api_v1_portal_bookings_path, params: { booking: { client_site_id: f[:tower].id, coordinator_name: user.name, days: [ { date:, trips: } ] } },
                                      headers: as(portal_token(user)), as: :json
    expect(response).to have_http_status(:created), response.body
    json[:data]
  end
  def approve_all(id)
    within_tenant(company) { Booking.find(id).trips.each { Bookings::Approve.call(trip: it, user: staff, trip_value: 1) } }
  end
  def fee_of(booking_trip_id) = within_tenant(company) { ((BookingTrip.find(booking_trip_id).estimate_amount * 1.09).round(2) / 2).round(2) }

  it "keeps the company's policy and a client's own, with the checks of the policy dialog" do
    sign_in_as(staff)
    get api_v1_cancellation_policy_path
    expect(json[:data]).to include(source: "default", gst_on: true,
                                   text: "Free if cancelled 48 hours or more before pick-up; 50% of the trip price if less than 48 hours before; " \
                                         "the full price on the day of the trip. Fees include GST.")
    expect(json.dig(:data, :tiers)).to eq([ { when: "hours", hours: 48, fee: "pct", value: 50, text: "50%, less than 48 hours before" },
                                           { when: "day", hours: nil, fee: "pct", value: 100, text: "Full, on the day" } ])

    { [ { when: "hours", fee: "pct", value: 50 } ] => "Tier 1: enter the hours, a whole number above 0",
      [ { when: "hours", hours: 24, fee: "pct", value: 120 } ] => "Tier 1: enter a whole percentage from 0 to 100",
      [ { when: "day", fee: "pct", value: 50 }, { when: "day", fee: "amount", value: 80 } ] => "There is more than one On the Day tier. Keep one",
      [ { when: "hours", hours: 24, fee: "pct", value: 50 }, { when: "hours", hours: 24, fee: "amount", value: 10 } ] => "Two tiers say Under 24 hours. Change one of them" }.each do |tiers, error|
      put api_v1_cancellation_policy_path, params: { tiers: }, as: :json
      expect(json.dig(:error, :message)).to eq(error)
    end

    put api_v1_cancellation_policy_path, params: { tiers: [ { when: "hours", hours: 72, fee: "pct", value: 25 }, { when: "hours", hours: 24, fee: "amount", value: 50 },
                                                            { when: "day", fee: "pct", value: 100 } ] }, as: :json
    expect(json[:data]).to include(source: "company",
                                   text: "Free if cancelled 72 hours or more before pick-up; 25% of the trip price if less than 72 hours before; " \
                                         "a S$50.00 admin fee if less than 24 hours before; the full price on the day of the trip. Fees include GST.")

    put api_v1_client_cancellation_policy_path(f[:google]), params: { own: true, tiers: [ { when: "day", fee: "pct", value: 50 } ] }, as: :json
    expect(json[:data]).to include(own: true, source: "client", text: "Free if cancelled before the day of the trip; 50% of the trip price on the day of the trip. Fees include GST.")
    get api_v1_client_path(f[:google])
    expect(json.dig(:data, :cancellation_policy)).to include(own: true)
    put api_v1_client_cancellation_policy_path(f[:google]), params: { own: false }, as: :json
    expect(json[:data]).to include(own: false, source: "company")
  end

  it "copies the policy onto each booking: a later change only affects new bookings, older ones fall back and say so" do
    data = portal_book(f[:mo], date: "2026-11-10")
    sign_in_as(staff)
    put api_v1_cancellation_policy_path, params: { tiers: [ { when: "day", fee: "pct", value: 100 } ] }, as: :json
    get api_v1_booking_path(data[:id])
    expect(json.dig(:data, :cancellation, :policy)).to include(copied: true, note: "Policy taken when the booking was made",
                                                               text: a_string_starting_with("Free if cancelled 48 hours or more before pick-up"))
    within_tenant(company) { Booking.find(data[:id]).cancellation_policy.destroy! }
    get api_v1_booking_path(data[:id])
    expect(json.dig(:data, :cancellation, :policy)).to include(copied: false, source: "company", note: "No copy on this older booking: the company’s policy now",
                                                               text: a_string_starting_with("Free if cancelled before the day of the trip"))
  end

  it "lets the booker and the site's admins cancel in the Client Portal: free at once, or a request for confirmed trips" do
    data = portal_book(f[:mo], date: "2026-11-03", trips: [ trip, trip("15:00") ])
    a, b = data[:trips]
    approve_all(data[:id])
    within_tenant(company) { BookingTrip.find(b[:id]).update!(status: "pending") } # one trip not confirmed yet

    [ f[:fin], f[:sa_b] ].each do |user|
      get api_v1_portal_booking_path(data[:id]), headers: as(portal_token(user))
      next expect(response).to have_http_status(:not_found) if user == f[:sa_b] # not their site: not even seen

      expect(json.dig(:data, :cancellation)).to include(can_cancel: false, policy_text: a_string_starting_with("Free if cancelled 48 hours"))
      post cancel_api_v1_portal_booking_path(data[:id]), params: { scope: "booking" }, headers: as(portal_token(user)), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    token = portal_token(f[:sa])
    get cancel_api_v1_portal_booking_path(data[:id]), headers: as(token)
    dialog = json[:data]
    expect(dialog[:kinds].pluck(:label)).to eq([ "Whole Booking", "One Trip" ])
    whole = dialog[:choices].find { it[:key] == "booking" }
    expect(whole).to include(action: "Send Cancellation Request", fee_text: "S$#{format('%.2f', fee_of(a[:id]))} incl. GST")
    expect(whole[:rows].pluck(:tier)).to eq([ "50%, less than 48 hours before", "Not confirmed yet: cancels now, free" ])
    expect(whole[:what]).to start_with("1 trip is not confirmed yet: cancelled at once, no fee. 1 confirmed trip goes to SimpleDrive as a request.")

    post cancel_api_v1_portal_booking_path(data[:id]), params: { scope: "booking", reason: "Event moved" }, headers: as(token), as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(json[:meta][:cancelled_trip_ids]).to eq([ b[:id] ])
    expect(json[:data]).to include(status: "cancel_requested", status_label: "Cancellation Requested")
    expect(json.dig(:data, :cancellation, :request_text)).to eq("Cancellation requested, waiting for SimpleDrive to confirm (1 trip).")
    rows = json.dig(:data, :trips).index_by { it[:id] }
    expect(rows[a[:id]]).to include(status: "cancel_requested", cancellation: hash_including(status: "requested", can_cancel: false,
                                                                                             text: a_string_starting_with("Cancellation requested, waiting for SimpleDrive. Fee if confirmed")))
    expect(rows[b[:id]]).to include(status: "cancelled", cancellation: hash_including(status: "cancelled", text: a_string_including("Free, not confirmed yet")))

    sign_in_as(staff)
    get api_v1_bookings_path, params: { tab: "pending" }
    expect(json[:data].find { it[:id] == data[:id] }).to include(status_label: "Cancellation Requested")
    within_tenant(company) { expect(BookingEvent.where(kind: %w[client_cancelled cancel_request]).pluck(:kind)).to contain_exactly("client_cancelled", "cancel_request") }
  end

  it "confirms a request in Convoy OS with a reduced fee (reason internal), cancels the runs and bills the fee on the next invoice" do
    data = portal_book(f[:mo], date: "2026-11-03")
    approve_all(data[:id])
    a = data[:trips].first
    post cancel_api_v1_portal_booking_path(data[:id]), params: { scope: "booking", reason: "Event moved" }, headers: as(portal_token(f[:mo])), as: :json
    request_id = json[:meta][:request_id]
    policy_fee = fee_of(a[:id])

    sign_in_as(staff)
    get api_v1_booking_path(data[:id])
    expect(json.dig(:data, :cancellation, :request_waiting)).to include(ids: [ request_id ], requested_by_name: "Mo", source: "portal",
                                                                        text: a_string_starting_with("Mo asked to cancel 1 trip on 02/11/2026 in the Client Portal."))
    get preview_api_v1_booking_cancellations_path(data[:id]), params: { request_id:, fee_kind: "reduce", amount: 10 }
    expect(json[:data]).to include(title: "Confirm Cancellation", policy_fee: policy_fee.to_s, fee: "10.0", billing: "next_invoice", action: "Confirm Cancellation",
                                   billing_text: "Billed after the trip: the fee goes on Google’s next invoice; the cancelled trips come off.")

    post confirm_api_v1_booking_cancellation_path(data[:id], request_id), params: { fee_kind: "reduce", amount: 10 }, as: :json
    expect(json.dig(:error, :message)).to eq("Enter the reason for the lower fee (internal, never shown to the customer)")
    post confirm_api_v1_booking_cancellation_path(data[:id], request_id), params: { fee_kind: "reduce", amount: policy_fee, internal_reason: "Goodwill" }, as: :json
    expect(json.dig(:error, :message)).to eq("Enter a fee below the policy fee of S$#{format('%.2f', policy_fee)}")
    post confirm_api_v1_booking_cancellation_path(data[:id], request_id), params: { fee_kind: "reduce", amount: 10, internal_reason: "Goodwill" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    done = json.dig(:data, :cancellation, :log, 0)
    expect(done).to include(kind: "cancellation", source: "portal", requested_by_name: "Mo", cancelled_by_name: "Ops Amy", fee: "10.0", fee_type: "reduced",
                            billing: "next_invoice", request_id:, override: hash_including(kind: "reduce", reason: "Goodwill", by: "Ops Amy"), accounting: true)
    expect(json[:data]).to include(tab: "cancelled", status_label: "Cancelled")
    within_tenant(company) do
      expect(TripOccurrence.where(trip: Trip.where(booking_trip_id: a[:id])).pluck(:status, :cancelled_by_client)).to eq([ [ "cancelled", true ] ])
    end

    get accounting_api_v1_booking_cancellation_path(data[:id], done[:id])
    expect(json.dig(:data, :steps).pluck(:text))
      .to eq([ "Add the cancellation fee to Google’s next invoice: S$9.17 + GST S$0.83 (standard-rated). Line: Cancellation fee, 3 Nov 9:00\u00a0AM trip, 50%, less than 48 hours before" ])

    # The customer sees the fee and "reduced from", never the office's reason
    get api_v1_portal_booking_path(data[:id]), headers: as(portal_token(f[:mo]))
    log = json.dig(:data, :cancellation, :log, 0)
    expect(log).to include(fee_type: "reduced", summary: "Cancellation fee S$10.00 incl. GST, reduced from S$#{format('%.2f', policy_fee)} incl. GST. Charged on your next invoice.")
    expect(response.body).not_to include("Goodwill")
    expect(log).not_to have_key(:override)

    # Client Invoices: the fee from the booking, once
    sign_in_as(staff)
    get ready_api_v1_finance_invoices_path, params: { month: "2026-11" }
    expect(json[:data]).to eq([]) # 3 Nov is after today
    travel_to Time.zone.local(2026, 12, 1, 9, 0)
    post api_v1_finance_invoices_path, params: { client_id: f[:google].id, month: "2026-11" }, as: :json
    line = json.dig(:data, :lines).find { it[:source] == "late_cancel" }
    expect(line).to include(amount: "9.17", description: a_string_starting_with("Cancellation fee, 3 Nov 9:00\u00a0AM trip, 50%, less than 48 hours before ("))
    expect(line[:runs].sole).to include(booking_cancellation_item_id: be_present, occurrence_id: nil)
  end

  it "declines a request, and cancels for the client with the fee waived" do
    data = portal_book(f[:mo], date: "2026-11-02", trips: [ trip("18:00") ])
    approve_all(data[:id])
    post cancel_api_v1_portal_booking_path(data[:id]), params: { scope: "booking" }, headers: as(portal_token(f[:mo])), as: :json
    request_id = json[:meta][:request_id]

    sign_in_as(staff)
    post decline_api_v1_booking_cancellation_path(data[:id], request_id), params: { note: "Buses already on the way" }, as: :json
    expect(json.dig(:data, :cancellation, :log, 0)).to include(status: "declined", resolution_note: "Buses already on the way")
    expect(json[:data][:cancellation]).to include(request_waiting: nil)
    expect(json.dig(:data, :days, 0, :trips, 0, :status)).to eq("approved")

    get preview_api_v1_booking_cancellations_path(data[:id]), params: { scope: "booking", fee_kind: "waive" }
    expect(json[:data]).to include(title: "Cancel Booking", fee: "0.0", action: "Cancel for the Client")
    expect(json.dig(:data, :items).sole).to include(tier: "Full, on the day")
    post api_v1_booking_cancellations_path(data[:id]), params: { scope: "booking", how: "phone", fee_kind: "waive", internal_reason: "Weather" }, as: :json
    expect(json.dig(:error, :message)).to eq("Enter who asked to cancel")
    post api_v1_booking_cancellations_path(data[:id]), params: { scope: "booking", requested_by_name: "Mo", how: "phone", reason: "Rain", fee_kind: "waive",
                                                                internal_reason: "Weather" }, as: :json
    expect(response).to have_http_status(:created), response.body
    expect(json.dig(:data, :cancellation, :log, 0)).to include(fee: "0.0", fee_type: "waived", how: "phone", reason: "Rain", billing: "none",
                                                              override: hash_including(kind: "waive", reason: "Weather"))

    get api_v1_portal_booking_path(data[:id]), headers: as(portal_token(f[:mo]))
    expect(json.dig(:data, :cancellation, :log, 0, :summary)).to eq("No cancellation fee, fee waived by SimpleDrive.")
    expect(response.body).not_to include("Weather")
  end

  # OS API-ISSUES #44: a request recorded before 17/11 kept no trips (the old model fell back to the scope's trips).
  it "gives old requests recorded with no trips their trips back, with the fee quoted then, and says \"in the office\"" do
    require Rails.root.join("db/migrate/20261209120000_backfill_old_cancellation_request_items")
    data = portal_book(f[:mo], date: "2026-11-05", trips: [ trip("09:00"), trip("18:00") ])
    approve_all(data[:id])
    old = within_tenant(company) do
      Booking.find(data[:id]).cancellations.create!(company_id: company.id, kind: "request", status: "open", source: "os", scope: "booking",
                                                    requested_by_name: "Jason Lee", requested_by: staff, requested_at: Time.current, policy_fee: 30)
    end
    ActiveRecord::Migration.suppress_messages { BackfillOldCancellationRequestItems.new.migrate(:up) }

    items = within_tenant(company) { old.reload.items.to_a }
    expect(items.map(&:booking_trip_id)).to eq(data[:trips].map { it[:id] })
    expect(items.sum(&:policy_fee)).to eq(30)
    expect(old.value).to eq(items.sum(&:price))
    sign_in_as(staff)
    get api_v1_booking_path(data[:id])
    expect(json.dig(:data, :cancellation, :request_waiting)).to include(
      trips_count: 2, policy_fee: "30.0", text: a_string_starting_with("Jason Lee asked to cancel 2 trips on 02/11/2026 in the office. Policy fee S$30.00")
    )
  end

  it "tells the customer to call when a trip is under way" do
    data = portal_book(f[:mo], date: "2026-11-02", trips: [ trip("10:00") ])
    approve_all(data[:id])
    travel_to Time.zone.local(2026, 11, 2, 10, 5)
    get api_v1_portal_booking_path(data[:id]), headers: as(portal_token(f[:mo]))
    expect(json.dig(:data, :trips, 0, :cancellation)).to include(can_cancel: false, text: "Under way. To cancel, call SimpleDrive on +65 6123 4567")
    expect(json.dig(:data, :cancellation, :can_cancel)).to be(false)
  end
end
