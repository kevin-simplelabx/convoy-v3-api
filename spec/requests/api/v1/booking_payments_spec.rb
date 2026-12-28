require "rails_helper"

# Booking payments (V3 F2): When They Pay per client (Billing Details, Managed Clients card) copied onto each booking;
# pay before the trip (Issue Invoice, automatic once every trip is decided, Invoice Extra Trips, due dates); after the
# trip per booking (Invoice Booking) and monthly (the month-end invoice); the worked-out payment status on the list, the
# booking detail and the Client Portal; Mark Refunded / Mark Received after a prepaid cancellation.
RSpec.describe "Booking payments" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy") }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      google = create(:client, name: "Google", uen: "200817984R")
      tower = google.sites.create!(company_id: company.id, name: "Tower A")
      { small:, google:, tower:, member: portal_user(google, email: "mo@google.com", role: "member", sites: [ tower ]) }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  def trip(start = "09:00") = { kind: "one_way", start_time: start, pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
                                vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
  def book(client, date, trips: [ trip ])
    within_tenant(company) do
      Bookings::Save.call(booking: Booking.new, params: { client_id: client.id, coordinator_name: "Amy Tan", days: [ { date:, trips: } ] }, actor: staff)
                     .tap { it.trips.load }
    end
  end
  def approve(trip) = within_tenant(company) { Bookings::Approve.call(trip: BookingTrip.find(trip.id), user: staff, trip_value: 1) }
  def timing!(client, timing) = within_tenant(company) { client.update!(payment_timing: timing) }
  def show(booking)
    get api_v1_booking_path(booking)
    expect(response).to have_http_status(:ok), response.body
    json.dig(:data, :payment)
  end
  def pay(invoice_id, amount)
    post payments_api_v1_finance_invoice_path(invoice_id), params: { amount:, method: "PayNow", paid_on: Date.current }, as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  it "keeps When They Pay in Billing Details and the Managed Clients card; each new booking takes a copy" do
    sign_in_as(staff)
    get api_v1_finance_billing_path(f[:google].id)
    expect(json.dig(:data, :payment)).to eq(timing: "month", timing_label: "After the trip, monthly", terms_days: 30, text: "After the trip, monthly, 30 days",
                                          pay_day: nil, pay_day_text: nil)
    expect(json.dig(:data, :payment_timings).pluck(:value)).to eq(%w[month booking before])

    patch api_v1_finance_billing_path(f[:google].id), params: { billing: { payment_timing: "weekly" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    patch api_v1_finance_billing_path(f[:google].id), params: { billing: { payment_timing: "before", payment_terms_days: 14 } }, as: :json
    expect(json.dig(:data, :payment)).to include(timing: "before",
                                                 text: "Before the trip: due 7 days after the invoice, no later than 3 days before the first trip")
    get api_v1_client_path(f[:google])
    expect(json.dig(:data, :payment)).to include(timing: "before", terms_days: 14)

    person = within_tenant(company) { create(:client, kind: "individual", name: "Tan Wei Ming", phone: "+65 9123 4567") }
    get api_v1_client_path(person)
    expect(json.dig(:data, :payment)).to include(timing: "before", terms_days: 0)

    booking = book(f[:google], "2026-11-20")
    expect(booking).to have_attributes(payment_timing: "before", payment_terms_days: 14)
    patch api_v1_finance_billing_path(f[:google].id), params: { billing: { payment_timing: "" } }, as: :json # no "Default" choice any more
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :fields, 0, :field)).to eq("payment_timing")
    patch api_v1_finance_billing_path(f[:google].id), params: { billing: { payment_timing: "month" } }, as: :json
    expect(json.dig(:data, :payment)).to include(timing: "month")
    expect(show(booking)).to include(timing: "before", copied: true, key: "not_invoiced", label: "Not Invoiced Yet", sub: "Invoiced when the booking is confirmed")

    # An older booking (no copy): the client's setting now, and it says so
    within_tenant(company) { booking.update!(payment_timing: nil, payment_terms_days: nil) }
    expect(show(booking)).to include(timing: "month", copied: false, key: "after", label: "Billed After Trip",
                                     timing_text: "After the trip, monthly, 14 days (client setting now; older booking)")
  end

  it "invoices a pay-before booking by itself once every trip is decided, and follows its payments" do
    timing!(f[:google], "before")
    booking = book(f[:google], "2026-11-20", trips: [ trip("09:00"), trip("18:00") ])
    first, second = booking.trips.sort_by(&:start_time)
    approve(first)
    sign_in_as(staff)
    expect(show(booking)).to include(key: "not_invoiced", can_issue_invoice: true, issue_label: "Issue Invoice", trips_to_invoice: 1, invoices: [])

    approve(second) # nothing left to decide: issued at once, due 7 days after (9 Nov), before 17 Nov
    invoice = within_tenant(company) { booking.reload.invoices.sole }
    expect(invoice).to have_attributes(status: "issued", issued_on: Date.new(2026, 11, 2), due_on: Date.new(2026, 11, 9), terms_days: 7, issued_by: staff,
                                       client_site_id: nil, period_from: Date.new(2026, 11, 20))
    expect(invoice.lines.map(&:source)).to eq(%w[booking_trip booking_trip])
    expect(invoice.lines.first).to have_attributes(ref: booking.number, description: "Ad Hoc / Charter, 20/11/2026 9:00\u00a0AM", details: "Changi to Marina",
                                                   amount: first.estimate_amount)
    expect(invoice.total).to eq(((first.estimate_amount + second.estimate_amount) * 1.09).round(2))
    money = ->(x) { Cancellations.money(x) }
    expect(show(booking)).to include(key: "awaiting", label: "Awaiting Payment", tone: "info", can_issue_invoice: false, invoice_id: invoice.id,
                                     record_payment_open: true, sub: "Invoice #{invoice.number} #{money.(invoice.total)}, due 09/11/2026")

    get api_v1_bookings_path(tab: "approved")
    expect(json[:data].find { it[:id] == booking.id }[:payment]).to include(key: "awaiting", label: "Awaiting Payment")

    pay(invoice.id, 100)
    expect(show(booking)).to include(key: "part", label: "Partly Paid", sub: "#{money.(invoice.total - 100)} left on invoice #{invoice.number}, due 09/11/2026",
                                     invoice_text: "Invoice #{invoice.number}: #{money.(invoice.total)}, paid S$100.00, #{money.(invoice.total - 100)} to pay")
    pay(invoice.id, invoice.total - 100)
    expect(show(booking)).to include(key: "paid", tone: "success", sub: "Invoice #{invoice.number}", record_payment_open: false)

    # Its runs are on the booking's invoice: never on the month-end Client Invoices
    travel_to Time.zone.local(2026, 11, 21, 9, 0)
    expect(within_tenant(company) { ClientInvoices::Billable.call(month: Date.new(2026, 11, 1), client_id: f[:google].id) }).to be_empty
  end

  it "invoices trips confirmed later separately (Invoice Extra Trips), never changing an issued invoice; short notice is due at once" do
    timing!(f[:google], "before")
    booking = book(f[:google], "2026-11-04", trips: [ trip("09:00"), trip("18:00") ])
    first, second = booking.trips.sort_by(&:start_time)
    approve(first)
    sign_in_as(staff)
    post issue_invoice_api_v1_booking_path(booking)
    expect(response).to have_http_status(:ok), response.body
    one = within_tenant(company) { ClientInvoice.find(json.dig(:meta, :invoice_id)) }
    expect(one).to have_attributes(due_on: Date.new(2026, 11, 2), terms_days: 0) # booked less than 3 days ahead
    expect(json.dig(:data, :payment)).to include(key: "due_now", label: "Due Now", can_issue_invoice: false)
    post issue_invoice_api_v1_booking_path(booking)
    expect(json.dig(:error, :message)).to eq("Every confirmed trip of this booking is already invoiced")

    approve(second)
    two = within_tenant(company) { booking.reload.invoices.where.not(id: one.id).sole }
    expect(one.reload.lines.size).to eq(1)
    expect(two.notes).to include("More trips on this booking.")
    expect(show(booking)).to include(key: "due_now", sub: "Invoices #{one.number}, #{two.number} #{Cancellations.money(one.total + two.total)}",
                                     invoices: [ hash_including(id: one.id), hash_including(id: two.id) ])

    travel_to Time.zone.local(2026, 11, 3, 9, 0)
    expect(show(booking)).to include(key: "overdue", tone: "danger", sub: "Invoices #{one.number}, #{two.number} was due 02/11/2026")

    # Void frees the trips: Issue Invoice again
    post void_api_v1_finance_invoice_path(two)
    expect(show(booking)).to include(can_issue_invoice: true, issue_label: "Invoice Extra Trips", trips_to_invoice: 1)
  end

  it "drafts the invoice of a per-booking client once its trips are done, and shows month-end invoicing" do
    timing!(f[:google], "booking")
    booking = book(f[:google], "2026-11-05")
    approve(booking.trips.first)
    monthly = within_tenant(company) { create(:client, name: "DBS", payment_terms_days: 30) }
    other = book(monthly, "2026-11-05")
    approve(other.trips.first)
    sign_in_as(staff)
    expect(show(booking)).to include(key: "after", label: "Billed After Trip", sub: "Invoiced once the trips are done", can_invoice_booking: false)
    post invoice_booking_api_v1_booking_path(booking)
    expect(json.dig(:error, :message)).to eq("Nothing to invoice yet: the trips are not done. Invoice the booking after the last trip")

    travel_to Time.zone.local(2026, 11, 6, 9, 0)
    expect(show(booking)).to include(can_invoice_booking: true)
    get ready_api_v1_finance_invoices_path(month: "2026-11")
    expect(json[:data].pluck(:name)).to eq([ "DBS" ]) # per-booking runs are left off the month-end

    post invoice_booking_api_v1_booking_path(booking)
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(status: "draft", booking_id: booking.id, booking_number: booking.number, terms_days: 30)
    expect(json.dig(:data, :lines).sole).to include(source: "trip")
    draft_id = json.dig(:data, :id)
    post invoice_booking_api_v1_booking_path(booking)
    expect(json.dig(:data, :id)).to eq(draft_id) # the open draft
    expect(show(booking)).to include(key: "after", draft_invoice_id: draft_id) # a draft does not count

    post issue_api_v1_finance_invoice_path(draft_id)
    number = json.dig(:data, :number)
    expect(show(booking)).to include(key: "invoiced", label: "Invoiced", tone: "info", sub: "Invoice #{number}: Issued", can_invoice_booking: false)

    # Monthly: on the month-end invoice once it is issued
    expect(show(other)).to include(key: "after", sub: "On the month-end invoice")
    month = within_tenant(company) { ClientInvoices::Draft.call(client: monthly, month: Date.new(2026, 11, 1), user: staff) }
    post issue_api_v1_finance_invoice_path(month)
    month_number = json.dig(:data, :number)
    expect(show(other)).to include(key: "invoiced", sub: "Invoice #{month_number}: Issued")
  end

  it "shows Refund Due after cancelling a paid booking (until marked); on an unpaid one the fee is left on the invoices" do
    timing!(f[:google], "before")
    paid = book(f[:google], "2026-11-03") # tomorrow: 50% under the default policy
    approve(paid.trips.first)
    sign_in_as(staff)
    invoice = within_tenant(company) { paid.reload.invoices.sole }
    pay(invoice.id, invoice.total)
    cancel = ->(b) do
      post api_v1_booking_cancellations_path(b), params: { scope: "booking", requested_by_name: "Amy Tan", how: "phone", reason: "Trip called off", fee_kind: "policy" }, as: :json
      expect(response).to have_http_status(:created), response.body
      within_tenant(company) { b.cancellations.is_cancellation.sole }
    end
    row = cancel.(paid)
    fee = (invoice.total / 2).round(2)
    expect(row).to have_attributes(paid_amount: invoice.total, fee:, billing: "refund", refund_amount: invoice.total - fee)
    expect(show(paid)).to include(key: "refund_due", label: "Refund Due", sub: "#{Cancellations.money(invoice.total - fee)} to refund after the cancellation",
                                  cancellation_money: [ hash_including(cancellation_id: row.id, kind: "refund", action: "Mark Refunded", done: false) ])

    post mark_refunded_api_v1_booking_cancellation_path(paid, row), params: { reference: "DBS-7781" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(json.dig(:data, :payment)).to include(key: "refunded", label: "Refunded",
                                                 cancellation_money: [ hash_including(done: true, action: nil, marked_by: "Ops Amy", reference: "DBS-7781") ])
    post mark_refunded_api_v1_booking_cancellation_path(paid, row), as: :json
    expect(json.dig(:error, :code)).to eq("already_marked")
    post mark_received_api_v1_booking_cancellation_path(paid, row), as: :json
    expect(json.dig(:error, :message)).to eq("Nothing is due on this cancellation, so nothing to mark")

    unpaid = book(f[:google], "2026-11-03")
    approve(unpaid.trips.first)
    row = cancel.(unpaid)
    expect(row).to have_attributes(paid_amount: 0, billing: "due", due_amount: row.fee)
    # Convoy Invoices (V3 F3): credit note for the full value, fee invoice paid from it; the fee is left on the invoices
    numbers = within_tenant(company) { unpaid.reload.invoices.select(&:invoice?).map(&:number) }
    expect(numbers.size).to eq(2)
    expect(show(unpaid)).to include(key: "due_now", cancellation_money: [], sub: "Invoices #{numbers.join(', ')} #{Cancellations.money(row.fee)}")
    post mark_received_api_v1_booking_cancellation_path(unpaid, row), params: { reference: "PayNow 0302" }, as: :json
    expect(json.dig(:error, :code)).to eq("on_invoice")
    # Prepaid cancellations are settled on the booking, never on the month-end invoice
    travel_to Time.zone.local(2026, 11, 4, 9, 0)
    expect(within_tenant(company) { ClientInvoices::Billable.call(month: Date.new(2026, 11, 1), client_id: f[:google].id) }).to be_empty
  end

  it "shows the payment line in the Client Portal booking detail" do
    timing!(f[:google], "before")
    post api_v1_portal_bookings_path, params: { booking: { client_site_id: f[:tower].id, coordinator_name: "Mo", days: [ { date: "2026-11-20", trips: [ trip ] } ] } },
                                      headers: as(portal_token(f[:member])), as: :json
    expect(response).to have_http_status(:created), response.body
    id = json.dig(:data, :id)
    expect(within_tenant(company) { Booking.find(id) }).to have_attributes(payment_timing: "before", payment_terms_days: 30)
    get api_v1_portal_booking_path(id), headers: as(portal_token(f[:member]))
    expect(json.dig(:data, :payment)).to eq(key: "not_invoiced", label: "Not Invoiced Yet", tone: "neutral", sub: "Invoiced when the booking is confirmed",
                                            timing: "before", timing_label: "Before the trip", copied: true,
                                            timing_text: "Before the trip: due 7 days after the invoice, no later than 3 days before the first trip")
  end
end
