require "rails_helper"

# Booking emails (Bookings::Emails): E10 to the approver of the current Client Portal step, E9 received / confirmed /
# changed / declined / cancelled to the person who booked (V8-B4: Booking ID, trip list, booking links, Convoy App block),
# E14 to the booker and E15 to the company's booking staff (Also by Email) for a cancellation request, E14 again when
# Convoy OS confirms it with a reduced fee. Sent as "SimpleDrive via Convoy"; the internal reason never reaches the
# customer. Every email is logged (booking_email_deliveries, V8-R4).
RSpec.describe "Booking emails" do
  include ActiveJob::TestHelper

  let(:company) { create(:company, code: "SD", name: "SimpleDrive", ops_email: "ops@simpledrive.sg") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy", email: "amy@simpledrive.sg") }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      google = create(:client, name: "Google")
      tower = google.sites.create!(company_id: company.id, name: "Tower A")
      { small:, google:, tower:,
        mo: portal_user(google, email: "mo@google.com", role: "member", sites: [ tower ], name: "Mei Lin Ong"),
        tan: portal_user(google, email: "tan@google.com", role: "sa", sites: [ tower ], name: "Jason Tan") }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    staff # an Also by Email coordinator (every kind on by default)
  end

  around { |ex| perform_enqueued_jobs { ex.run } }

  def mails = ActionMailer::Base.deliveries
  def text(mail) = mail.text_part.body.to_s
  def to(address) = mails.select { it.to == [ address ] }

  def book(date: "2026-11-03")
    trip = { kind: "one_way", start_time: "09:00", pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
             vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
    post api_v1_portal_bookings_path, params: { booking: { client_site_id: f[:tower].id, coordinator_name: "Mei Lin Ong", days: [ { date:, trips: [ trip ] } ] } },
                                      headers: as(portal_token(f[:mo])), as: :json
    expect(response).to have_http_status(:created), response.body
    json[:data]
  end

  it "asks the approver (E10), then tells the booker received and confirmed (E9)" do
    within_tenant(company) do
      Portal::SaveApprovalRule.call(flow: ClientApprovalFlow.for!(f[:google], nil), params: { name: "All bookings", steps: [ { who: [ "site" ] } ], same_person: "once" })
    end
    data = book
    e10 = to("tan@google.com").sole
    expect(e10[:from].to_s).to eq("SimpleDrive via Convoy <no-reply@convoy.sg>")
    expect(e10.subject).to eq("Mei Lin Ong needs your approval for booking #{data[:number]}")
    expect(text(e10)).to include("Hi Jason Tan", "3 Nov 2026", "9:00\u00a0AM", "Changi", "Marina",
                                 "https://portal.convoy.sg/bookings/#{data[:id]}?action=approve", "https://portal.convoy.sg/bookings/#{data[:id]}?action=decline")
    expect(to("mo@google.com")).to be_empty

    post approve_api_v1_portal_booking_path(data[:id]), headers: as(portal_token(f[:tan])), as: :json
    received = to("mo@google.com").sole
    expect(received.subject).to eq("Booking #{data[:code]} received")
    expect(text(received)).to include("Hi Mei Lin Ong", "SimpleDrive will confirm it soon.", "Booking ID: #{data[:code]}", "Date: 3 Nov 2026",
                                      "Pickup Time: 9:00\u00a0AM", "From: Changi", "To: Marina", "Vehicle: 13-seater", "Estimate: S$",
                                      "View Booking: https://convoy.sg/booking/#{data[:code]}", "Edit Link: https://convoy.sg/booking/#{data[:code]}",
                                      "Share it only with people you trust", "View-Only Link (for passengers): https://convoy.sg/view/#{data[:view_code]}",
                                      "add this Booking ID: https://app.convoy.sg/bookings/add?code=#{data[:code]}")
    expect(received.html_part.body.to_s).to include("Get the Convoy App", "https://convoy.sg/view/#{data[:view_code]}")

    within_tenant(company) { Bookings::Approve.call(trip: Booking.find(data[:id]).trips.first, user: staff, trip_value: 1) }
    confirmed = to("mo@google.com").last
    expect(confirmed.subject).to eq("Booking #{data[:code]} confirmed")
    expect(text(confirmed)).to include("Bus details come 24 hours before the trip.", "Price: S$", "Edit Link")

    log = within_tenant(company) { BookingEmailDelivery.order(:id).pluck(:kind, :variant, :recipient_email, :status) }
    expect(log).to eq([ [ "e10", nil, "tan@google.com", "sent" ], %w[e9 received mo@google.com sent], %w[e9 confirmed mo@google.com sent] ])
    expect(within_tenant(company) { BookingEmailDelivery.last.message_id }).to eq(confirmed.message_id)
  end

  it "tells the booker when the company declines a trip, with the reason (E9 declined: View Booking, no links)" do
    data = book
    expect(to("mo@google.com").map(&:subject)).to eq([ "Booking #{data[:code]} received" ])
    within_tenant(company) { Bookings::TripAction.call(trip: Booking.find(data[:id]).trips.first, action: "reject", actor: staff, reason: "No bus that day") }
    mail = to("mo@google.com").last
    expect(mail.subject).to eq("Booking #{data[:code]} declined")
    expect(text(mail)).to include("SimpleDrive cannot take this booking.", "Reason: No bus that day", "View Booking: https://convoy.sg/booking/#{data[:code]}")
    expect(text(mail)).not_to include("Edit Link", "View-Only", "Convoy App", "Estimate")
  end

  it "tells the booker when the company cancels the run of a confirmed trip in the Scheduler, not when the client asked" do
    data = book
    within_tenant(company) do
      Bookings::Approve.call(trip: Booking.find(data[:id]).trips.first, user: staff, trip_value: 1)
      runs = TripOccurrence.where(trip: Trip.where(booking_trip_id: data[:trips].first[:id])).to_a
      expect(runs.size).to eq(1)
      Occurrences::Edit.new(runs.first, staff).cancel!
    end
    mail = to("mo@google.com").last
    expect(mail.subject).to eq("Booking #{data[:code]} cancelled")
    expect(text(mail)).to include("SimpleDrive has cancelled this booking. There is nothing to pay.")
    expect(text(mail)).not_to include("View Booking", "Edit Link", "Convoy App", "Price")
  end

  it "shows a changed pick-up time with the old one, and leaves the app block out for an App account's email (E9 changed)" do
    data = book
    within_tenant(company) do
      create(:app_identity, kind: "email", value: "mo@google.com")
      booking = Booking.find(data[:id])
      mail = BookingMailer.update(booking, booking.trips.to_a, "changed", "mo@google.com", "Mei Lin Ong", was: { booking.trips.first.id.to_s => "08:30" })
      expect(mail.subject).to eq("Booking #{data[:code]} changed")
      expect(text(mail)).to include("Please check and accept.", "Pickup Time: 9:00\u00a0AM (was 8:30\u00a0AM)", "Check and Accept: https://convoy.sg/booking/#{data[:code]}", "Edit Link")
      expect(text(mail)).not_to include("Convoy App", "Estimate", "Price")
    end
  end

  it "sends no E9 for a booking made in Convoy OS for a caller" do
    within_tenant(company) do
      booking = Booking.create!(client: f[:google], number: "SD26000999", coordinator_name: "Caller", coordinator_email: "caller@example.com", source: "console")
      Bookings::Emails.update(booking, "confirmed", trips: [ BookingTrip.new(start_time: 540) ])
    end
    expect(mails).to be_empty
    expect(within_tenant(company) { BookingEmailDelivery.count }).to eq(0)
  end

  it "logs a mail that MailGuard dropped on staging as filtered" do
    old = ENV["MAIL_ONLY_TO"]
    ENV["MAIL_ONLY_TO"] = "convoy.sg"
    book
    expect(mails).to be_empty
    expect(within_tenant(company) { BookingEmailDelivery.pluck(:kind, :status) }).to eq([ %w[e9 filtered] ])
  ensure
    ENV["MAIL_ONLY_TO"] = old
  end

  it "sends E14 + E15 for a request, then E14 when Convoy OS confirms it with a reduced fee" do
    data = book
    within_tenant(company) { Booking.find(data[:id]).trips.each { Bookings::Approve.call(trip: it, user: staff, trip_value: 1) } }
    mails.clear

    post cancel_api_v1_portal_booking_path(data[:id]), params: { scope: "booking", reason: "Event moved" }, headers: as(portal_token(f[:mo])), as: :json
    request_id = json[:meta][:request_id]
    requested = to("mo@google.com").sole
    expect(requested.subject).to eq("Cancellation requested: booking #{data[:number]}")
    expect(text(requested)).to include("This is the whole booking.", "3 Nov 2026, 9:00\u00a0AM, Changi to Marina", "(50%, less than 48 hours before)",
                                       "Expected Fee (incl. GST)")
    notice = to("amy@simpledrive.sg").sole
    expect(notice.subject).to eq("Cancellation to confirm: Google, booking #{data[:number]}")
    expect(text(notice)).to include("Mei Lin Ong", "https://os.convoy.sg/bookings/#{data[:id]}")
    mails.clear

    sign_in_as(staff)
    post confirm_api_v1_booking_cancellation_path(data[:id], request_id), params: { fee_kind: "reduce", amount: 10, internal_reason: "Goodwill" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(mails.size).to eq(1) # no E15 when the office confirms
    done = to("mo@google.com").sole
    expect(done.subject).to eq("Cancellation confirmed: booking #{data[:number]}")
    expect(text(done)).to include("Cancellation Fee (incl. GST): S$10.00", "SimpleDrive reduced the fee from S$", "to S$10.00",
                                  "The S$10.00 cancellation fee will be a line on your next invoice.")
    expect(done.body.to_s).not_to include("Goodwill")
  end
end
