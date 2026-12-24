require "rails_helper"

# Booking payment follow-up (V3 F4): Add Follow-up (ops and finance, no edit / delete, the latest date counts), the Bookings list
# (All tab, Payment filter + counts in SQL, "Follow up today / since"), the payment timeline on the booking detail, the read-only
# View of an invoice for people without Finance, and the follow-ups in the bell.
RSpec.describe "Booking payment follow-up" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive") }
  let(:finance) { create(:user, :admin, company:, name: "Fin Fay") }
  let(:ops) { create(:user, company:, name: "Ops Amy", permissions: []) }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      { small:, google: create(:client, name: "Google", uen: "200817984R", payment_timing: "before"), other: create(:client, name: "DBS", payment_timing: "month") }
    end
  end

  before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

  def trip(start = "09:00") = { kind: "one_way", start_time: start, pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
                                vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
  def book(client, date) = within_tenant(company) { Bookings::Save.call(booking: Booking.new, params: { client_id: client.id, coordinator_name: "Amy Tan", days: [ { date:, trips: [ trip ] } ] }, actor: finance).tap { it.trips.load } }
  def approve(booking) = within_tenant(company) { Bookings::Approve.call(trip: BookingTrip.find(booking.trips.first.id), user: finance, trip_value: 1) }
  def invoiced(date = "2026-11-20") = book(f[:google], date).tap { approve(it) }
  def invoice_of(booking) = within_tenant(company) { booking.reload.invoices.sole }
  def pay(invoice, amount = invoice.total)
    sign_in_as(finance)
    post payments_api_v1_finance_invoice_path(invoice.id), params: { amount:, method: "PayNow", paid_on: Date.current, reference: "PN-1" }, as: :json
    expect(response).to have_http_status(:ok), response.body
  end
  def follow(booking, user: ops, **params)
    sign_in_as(user)
    patch api_v1_session_path, params: { company_id: company.id }, as: :json if user.convoy_admin?
    post api_v1_booking_follow_ups_path(booking), params: { how: "call", note: "Said payment goes out Friday" }.merge(params), as: :json
  end
  def detail(booking)
    get api_v1_booking_path(booking)
    json[:data]
  end
  def list(**params)
    get api_v1_bookings_path(**params)
    expect(response).to have_http_status(:ok), response.body
    json
  end

  describe "Add Follow-up" do
    it "lets ops add one, keeps the latest date, and never touches the booking's lock_version" do
      booking = invoiced
      version = booking.reload.lock_version
      follow(booking, how: "email", note: "  Sent a reminder  ", next_on: "2026-11-05")
      expect(response).to have_http_status(:created), response.body
      expect(json[:meta][:follow_up_id]).to be_present
      expect(json.dig(:data, :follow_up)).to include(next_on: "2026-11-05", due: false)
      expect(within_tenant(company) { booking.reload.follow_up_on }).to eq(Date.new(2026, 11, 5))
      expect(booking.lock_version).to eq(version)
      row = within_tenant(company) { booking.follow_ups.sole }
      expect(row).to have_attributes(how: "email", note: "Sent a reminder", next_on: Date.new(2026, 11, 5), by: ops, by_name: "Ops Amy")

      follow(booking, user: finance, how: "meet", note: "Met their accountant", next_on: "2026-11-09")
      expect(response).to have_http_status(:created)
      follow(booking, how: "wa", note: "Paid half, rest next week") # no date: nothing to follow up on
      expect(within_tenant(company) { booking.reload.follow_up_on }).to be_nil
      expect(within_tenant(company) { booking.follow_ups.pluck(:how) }).to eq(%w[email meet wa])
    end

    it "needs a note, a known how and a date of today or later; Convoy Admin only views" do
      booking = invoiced
      follow(booking, note: " ")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Write what happened in the follow-up")
      follow(booking, how: "fax")
      expect(response).to have_http_status(:unprocessable_content)
      follow(booking, next_on: "2026-11-01")
      expect(json.dig(:error, :message)).to eq("Pick today or a later date to follow up again")
      follow(booking, next_on: "someday")
      expect(response).to have_http_status(:unprocessable_content)
      follow(booking, next_on: "2026-11-02")
      expect(response).to have_http_status(:created)
      follow(booking, user: create(:user, :convoy_admin))
      expect(response).to have_http_status(:forbidden)
      expect(within_tenant(company) { booking.follow_ups.count }).to eq(1)
    end

    it "is a record: no edit, no delete" do
      booking = invoiced
      follow(booking)
      row = within_tenant(company) { booking.follow_ups.sole }
      expect(within_tenant(company) { row.update(note: "changed") }).to be(false)
      expect(within_tenant(company) { row.destroy }).to be(false)
      expect(row.reload.note).to eq("Said payment goes out Friday")
    end
  end

  describe "Bookings list" do
    let!(:open_one) { invoiced("2026-11-20") }   # Awaiting Payment
    let!(:open_two) { invoiced("2026-11-21") }
    let!(:paid_one) { invoiced("2026-11-22").tap { pay(invoice_of(it)) } }
    let!(:month_one) { book(f[:other], "2026-11-23").tap { approve(it) } } # Billed After Trip: none

    it "filters in SQL: Not Paid, Overdue, Follow-up Due, Paid, with counts; tabs follow the filter; a filter uses All" do
      within_tenant(company) { invoice_of(open_two).update!(issued_on: Date.current - 9, due_on: Date.current - 2) }
      follow(open_one, next_on: "2026-11-02") # due today
      follow(paid_one, next_on: "2026-11-02") # paid: never due

      body = list
      expect(body[:meta]).to include(tab: "pending", payment: nil, payment_counts: { not_paid: 2, overdue: 1, follow_up_due: 1, paid: 1 })

      body = list(payment: "not_paid")
      expect(body[:meta]).to include(tab: "all", payment: "not_paid", counts: include(all: 2, approved: 2, pending: 0))
      expect(body[:data].pluck(:id)).to contain_exactly(open_one.id, open_two.id)
      expect(list(payment: "overdue")[:data].pluck(:id)).to eq([ open_two.id ])
      expect(list(payment: "follow_up_due")[:data].pluck(:id)).to eq([ open_one.id ])
      expect(list(payment: "paid")[:data].pluck(:id)).to eq([ paid_one.id ])
      expect(list(payment: "paid", tab: "approved")[:meta]).to include(tab: "approved", count: 1)
      expect(list(payment: "bogus")[:meta]).to include(payment: nil, tab: "pending")
      expect(list(tab: "all")[:data].size).to eq(4)
      expect(list(tab: "all")[:meta][:counts]).to include(all: 4)
    end

    it "says Follow up today / since dd/mm on the row only while it is due" do
      follow(open_one, next_on: "2026-11-02")
      travel_to Time.zone.local(2026, 11, 4, 9, 0)
      follow(open_two, next_on: "2026-11-04")
      follow(paid_one, next_on: "2026-11-04")
      rows = list(tab: "all")[:data].index_by { it[:id] }
      expect(rows[open_one.id][:follow_up]).to include(due: true, text: "Follow up since 02/11")
      expect(rows[open_two.id][:follow_up]).to include(due: true, text: "Follow up today")
      expect(rows[paid_one.id][:follow_up]).to include(due: false, text: nil)
      expect(rows[month_one.id][:follow_up]).to include(next_on: nil, due: false)
      expect(list(payment: "follow_up_due")[:data].size).to eq(2)

      pay(invoice_of(open_one)) # paid: no longer due
      expect(list(payment: "follow_up_due")[:data].pluck(:id)).to eq([ open_two.id ])
    end

    it "counts overdue by the status rules: a part-paid pay-before invoice is Partly Paid, a month-end one stays overdue" do
      within_tenant(company) { invoice_of(open_one).update!(issued_on: Date.current - 9, due_on: Date.current - 2) }
      pay(invoice_of(open_one), 50)
      expect(list[:meta][:payment_counts]).to include(overdue: 0, not_paid: 2)
      expect(list(tab: "all")[:data].find { it[:id] == open_one.id }[:payment]).to include(key: "part")
    end

    it "agrees with the Ruby status rules on every kind of booking" do
      within_tenant(company) do
        invoice_of(open_two).update!(issued_on: Date.current - 9, due_on: Date.current - 2)
        records = Booking.includes(:client, :trips, :cancellations, :payments).to_a
        results = BookingPayments::Loader.call(records)
        { "not_paid" => :open, "overdue" => :od, "paid" => :paid }.each do |filter, key|
          expected = records.select { BookingPayments.group(results[it.id].status).public_send(key) }.map(&:id)
          expect(Booking.payment_filter(filter).pluck(:id)).to match_array(expected), "#{filter}: SQL and Ruby differ"
        end
      end
    end
  end

  describe "payment timeline" do
    it "is worked out from the invoice, sends, payments, due date, cancellation money and follow-ups, then the next steps" do
      booking = invoiced
      invoice = invoice_of(booking)
      within_tenant(company) { invoice.sends.create!(to_emails: %w[ap@google.com], cc_emails: %w[boss@google.com], sent_by: finance) }
      follow(booking, how: "call", note: "No answer", next_on: "2026-11-04")
      travel_to Time.zone.local(2026, 11, 10, 9, 0) # past the due date (9 Nov) and the follow-up date
      sign_in_as(ops)
      payment = detail(booking)[:payment]
      titles = payment[:timeline].pluck(:title)
      expect(titles).to eq([ "Invoice #{invoice.number} issued: #{Cancellations.money(invoice.total)}, due 09/11/2026",
                             "Invoice #{invoice.number} sent to ap@google.com, CC boss@google.com", "Called: No answer",
                             "Invoice #{invoice.number} overdue: #{Cancellations.money(invoice.total)} not paid by 09/11/2026",
                             "Follow-up due on 04/11/2026", "Paid" ])
      expect(payment[:timeline].map { it.slice(:open, :tone).values }).to eq([ [ false, "info" ], [ false, "info" ], [ false, "neutral" ], [ false, "danger" ], [ true, "warning" ], [ true, "neutral" ] ])
      expect(payment[:timeline].first).to include(by: "Fin Fay", view: { id: invoice.id, kind: "invoice" })
      expect(payment[:timeline][2]).to include(by: "Ops Amy", sub: "Follow up again on 04/11/2026")
      expect(payment[:follow_up]).to include(due: true, due_text: "Follow-up due since 04/11/2026")

      pay(invoice, 20)
      follow(booking, how: "meet", note: "Agreed a payment date", next_on: "2026-11-12")
      timeline = detail(booking)[:payment][:timeline]
      expect(timeline.pluck(:title)).to include("#{Cancellations.money(20)} received for #{invoice.number} (PayNow PN-1)", "Follow up on 12/11/2026")
      expect(timeline.last).to include(title: "Paid", open: true)

      pay(invoice, invoice.total - 20)
      timeline = detail(booking)[:payment][:timeline]
      expect(timeline.last).to include(title: "Closed: paid in full", end: true, open: false)
      expect(timeline.pluck(:title)).not_to include("Follow up on 12/11/2026")
      expect(detail(booking)[:payment][:follow_up]).to include(due: false)
    end

    it "shows Refund Due then Closed: refunded, and the invoice waiting in the Invoice Log (Manual)" do
      booking = invoiced("2026-11-03")
      invoice = invoice_of(booking)
      pay(invoice)
      post api_v1_booking_cancellations_path(booking), params: { scope: "booking", requested_by_name: "Amy Tan", how: "phone", reason: "Called off", fee_kind: "policy" }, as: :json
      expect(response).to have_http_status(:created), response.body
      expect(detail(booking)[:payment][:timeline].pluck(:title)).to include(a_string_matching(/to refund after the cancellation/), a_string_matching(/\ACredit note .* issued/))
      expect(detail(booking)[:payment][:timeline].last).to include(title: "Refunded", open: true)
      cancellation = within_tenant(company) { booking.cancellations.is_cancellation.sole }
      post mark_refunded_api_v1_booking_cancellation_path(booking, cancellation), params: { reference: "DBS-1" }, as: :json
      timeline = detail(booking)[:payment][:timeline]
      expect(timeline.pluck(:title)).to include(a_string_matching(/Refund of .* paid back \(DBS-1\)/))
      expect(timeline.last).to include(title: "Closed: refunded", end: true)

      within_tenant(company) { FinanceSetting.current.update!(invoicing_mode: "manual") }
      waiting = invoiced("2026-11-25")
      expect(detail(waiting)[:payment][:timeline].first).to include(title: a_string_matching(/waiting in the Invoice Log/), view: nil, sub: "Finance makes it in the accounting software and ticks it off")
    end
  end

  describe "View on the timeline" do
    it "gives people without Finance the read-only invoice, only for documents of that booking" do
      booking = invoiced
      other = invoiced("2026-11-21")
      invoice = invoice_of(booking)
      sign_in_as(ops)
      get api_v1_booking_invoice_path(booking, invoice.id)
      expect(response).to have_http_status(:ok), response.body
      expect(json[:data]).to include(id: invoice.id, number: invoice.number, booking_id: booking.id)
      get api_v1_booking_invoice_path(booking, invoice_of(other).id)
      expect(response).to have_http_status(:not_found)
      get api_v1_finance_invoice_path(invoice.id) # the finance dialog stays finance only
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "bell" do
    it "lists a follow-up for each unsettled booking whose date has come, first and always unseen, until a new follow-up or paid" do
      booking = invoiced
      other = invoiced("2026-11-21")
      follow(booking, note: "Will pay Monday", next_on: "2026-11-03")
      follow(other, note: "Left a voicemail", next_on: "2026-11-09")
      get api_v1_booking_notifications_path
      expect(json[:data]).to be_empty
      expect(json[:meta]).to include(unseen_count: 0, follow_up_count: 0)

      travel_to Time.zone.local(2026, 11, 4, 9, 0)
      sign_in_as(finance) # finance gets the same bell
      get api_v1_booking_notifications_path
      item = json[:data].sole
      expect(item).to include(id: "follow_up-#{booking.id}", kind: "follow_up", message: "Follow up: #{booking.number} | Google", unseen: true,
                              status: "Awaiting Payment", last_note: "Will pay Monday", due_on: "2026-11-03", since: true, booking_id: booking.id)
      expect(item[:detail]).to start_with("Awaiting Payment: Invoice #{invoice_of(booking).number}").and end_with(". Last: Will pay Monday")
      expect(json[:meta]).to include(unseen_count: 1, follow_up_count: 1)
      patch seen_api_v1_booking_notifications_path
      get api_v1_booking_notifications_path
      expect(json[:meta]).to include(unseen_count: 1) # seen does not clear it

      follow(booking, note: "Promised Friday", next_on: "2026-11-06") # a new follow-up replaces the date
      get api_v1_booking_notifications_path
      expect(json[:data]).to be_empty

      travel_to Time.zone.local(2026, 11, 10, 9, 0)
      get api_v1_booking_notifications_path
      expect(json[:data].pluck(:booking_id)).to eq([ booking.id, other.id ]) # most overdue first
      pay(invoice_of(other))
      get api_v1_booking_notifications_path
      expect(json[:data].pluck(:booking_id)).to eq([ booking.id ])
    end
  end
end
