require "rails_helper"

# How You Invoice + Invoice Log (V3 F3): Finance Settings mode convoy | manual (saved at once); Manual = invoice records
# waiting in the Invoice Log (todo, no number, never invoiced or paid) + items, Mark Done (their number → issued), Undo,
# Add to Invoice Log from Client Invoices, credit notes; after a cancellation: credit note + fee invoice paid from the
# credit (Convoy) or log items (Manual), refund item in sync with Mark Refunded; open items kept after switching back.
RSpec.describe "Invoice Log" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive") }
  let(:staff) { create(:user, :admin, company:, name: "Ops Amy") }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      small = create(:vehicle_type, name: "13-seater", seats: 13)
      RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ small ]))
      google = create(:client, name: "Google", uen: "200817984R", payment_timing: "before")
      { small:, google: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(staff)
  end

  def trip(start = "09:00") = { kind: "one_way", start_time: start, pax: 10, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
                                vehicles: [ { vehicle_type_id: f[:small].id, count: 1 } ] }
  def book(date, client: f[:google])
    within_tenant(company) do
      Bookings::Save.call(booking: Booking.new, params: { client_id: client.id, coordinator_name: "Amy Tan", days: [ { date:, trips: [ trip ] } ] }, actor: staff)
                     .tap { it.trips.load }
    end
  end
  def approve(booking) = within_tenant(company) { booking.trips.each { Bookings::Approve.call(trip: BookingTrip.find(it.id), user: staff, trip_value: 1) } }
  def manual! = patch(invoicing_api_v1_finance_settings_path, params: { mode: "manual" }, as: :json)
  def payment(booking)
    get api_v1_booking_path(booking)
    json.dig(:data, :payment)
  end
  def items(tab = "open", q: nil)
    get api_v1_finance_invoice_log_path(tab:, q:)
    expect(response).to have_http_status(:ok), response.body
    json[:data]
  end
  def done(id, reference = nil, note = nil) = post(api_v1_finance_invoice_log_done_path(id), params: { reference:, note: }, as: :json)
  def cancel(booking)
    post api_v1_booking_cancellations_path(booking), params: { scope: "booking", requested_by_name: "Amy Tan", how: "phone", reason: "Trip called off", fee_kind: "policy" }, as: :json
    expect(response).to have_http_status(:created), response.body
    within_tenant(company) { booking.cancellations.is_cancellation.sole }
  end
  def pay(invoice_id, amount)
    post payments_api_v1_finance_invoice_path(invoice_id), params: { amount:, method: "PayNow", paid_on: Date.current }, as: :json
  end

  it "switches How You Invoice at once, refused while Finance Settings are locked" do
    get api_v1_finance_settings_path
    expect(json[:data]).to include(invoicing_mode: "convoy", invoicing_modes: [ { value: "convoy", label: "Convoy Invoices" }, { value: "manual", label: "Manual (Your Own Software)" } ])
    patch invoicing_api_v1_finance_settings_path, params: { mode: "xero" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    manual!
    expect(json[:data]).to include(invoicing_mode: "manual", invoicing_text: a_string_including("Finance > Invoice Log"))
    get api_v1_finance_invoice_log_summary_path
    expect(json[:data]).to eq(mode: "manual", manual: true, open_count: 0, done_count: 0, shown: true)

    post lock_api_v1_finance_settings_path
    patch invoicing_api_v1_finance_settings_path, params: { mode: "convoy" }, as: :json
    expect(json.dig(:error, :message)).to eq("Finance Settings are locked. Unlock them first, then change How You Invoice")
  end

  it "keeps a pay-before invoice in the log until Mark Done gives it the number from their software; Undo puts it back unless paid" do
    manual!
    booking = book("2026-11-20")
    approve(booking) # every trip decided: invoiced by itself
    invoice = within_tenant(company) { booking.reload.invoices.sole }
    expect(invoice).to have_attributes(status: "todo", number: nil, due_on: Date.new(2026, 11, 9))
    expect(payment(booking)).to include(key: "not_invoiced", label: "Not Invoiced Yet", sub: "In the Invoice Log for finance to make", in_invoice_log: true,
                                        can_issue_invoice: false, record_payment_open: false)

    list = items
    expect(list.sole).to include(kind: "invoice", kind_label: "New Invoice", title: "Invoice booking #{booking.number}, due 09/11/2026", sub: "Pay before the trip",
                                 amount: invoice.total.to_s, needs_number: true, reference_label: "Invoice Number in Your Software", status: "open",
                                 client: { id: f[:google].id, name: "Google" }, booking: { id: booking.id, number: booking.number },
                                 client_invoice: { id: invoice.id, kind: "invoice", number: nil, status: "todo" })
    expect(list.sole[:lines].sole).to start_with("#{booking.number} Ad Hoc / Charter, 20/11/2026 9:00\u00a0AM (Changi to Marina): S$")
    expect(items(q: booking.number).size).to eq(1)
    expect(items(q: "nothing like it")).to be_empty
    get api_v1_finance_invoices_path(tab: "in_log")
    expect(json[:data].sole).to include(id: invoice.id, display_status: "in_log", balance: nil)
    expect(json.dig(:meta, :counts)).to include(in_log: 1, unpaid: 0)
    pay(invoice.id, 10)
    expect(json.dig(:error, :message)).to eq("This invoice is still to do in the Invoice Log. Only an issued invoice can take payments, credit notes or emails") # never counts as invoiced or paid

    id = list.sole[:id]
    done(id)
    expect(json.dig(:error, :message)).to eq("Enter the invoice number you made in your software, then mark this done")
    done(id, " INV-0042 ", "Made in Xero")
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(status: "done", reference: "INV-0042", done_by: "Ops Amy", done_text: "Done by Ops Amy on 02/11/2026 | INV-0042 | Made in Xero",
                                   client_invoice: hash_including(number: "INV-0042", status: "issued"))
    expect(json[:meta]).to include(open_count: 0, done_count: 1)
    expect(payment(booking)).to include(key: "awaiting", sub: a_string_starting_with("Invoice INV-0042 "), in_invoice_log: false)
    done(id, "INV-0043")
    expect(json.dig(:error, :code)).to eq("already_done")

    post api_v1_finance_invoice_log_undo_path(id)
    expect(json[:data]).to include(status: "open", client_invoice: hash_including(number: nil, status: "todo"))
    done(id, "INV-0042")
    pay(invoice.id, 10)
    expect(response).to have_http_status(:ok), response.body
    post api_v1_finance_invoice_log_undo_path(id)
    expect(json.dig(:error, :code)).to eq("has_payments")

    other = book("2026-11-25")
    approve(other)
    done(items.sole[:id], "INV-0042")
    expect(json.dig(:error, :message)).to eq("INV-0042 is already used by another invoice or credit note. Enter the number your software gave this one")
  end

  it "adds Client Invoices drafts and credit notes to the log in Manual mode" do
    manual!
    within_tenant(company) { Client.find(f[:google].id).update!(payment_timing: "month") }
    booking = book("2026-11-20")
    approve(booking)
    sched = within_tenant(company) { Trip.find_by!(booking_trip_id: booking.trips.first.id) }
    post api_v1_finance_invoices_path, params: { trip_id: sched.id }, as: :json
    expect(response).to have_http_status(:created), response.body
    expect(json[:data]).to include(status: "draft", issue_label: "Add to Invoice Log")
    draft = json.dig(:data, :id)
    post issue_api_v1_finance_invoice_path(draft)
    expect(json[:data]).to include(status: "todo", number: nil, display_status: "in_log", log_item: hash_including(status: "open"))
    expect(items.sole).to include(kind: "invoice", title: "Invoice Google, 20/11/2026")
    expect(payment(booking)).to include(key: "after", sub: "In the Invoice Log for finance to make", in_invoice_log: true)

    done(items.sole[:id], "G-1001")
    post credit_note_api_v1_finance_invoice_path(draft), params: { amount: 10, reason: "Goodwill" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(json[:data]).to include(credited: "0.0", credit_notes: [ hash_including(number: nil, status: "todo") ]) # counts once made
    cn = items.sole
    expect(cn).to include(kind: "credit_note", title: "Credit note for G-1001 (Goodwill)", reference_label: "Credit Note Number", amount: "10.0")
    done(cn[:id], "CN-77")
    get api_v1_finance_invoice_path(draft)
    expect(json[:data]).to include(credited: "10.0")
  end

  it "Convoy Invoices: a prepaid cancellation makes the credit note and the fee invoice paid from it; the refund stays on the booking" do
    booking = book("2026-11-03") # tomorrow: 50%
    approve(booking)
    invoice = within_tenant(company) { booking.reload.invoices.sole }
    expect(invoice.number).to eq("INV-2026-000001")
    pay(invoice.id, invoice.total)
    row = cancel(booking)
    fee = row.fee

    docs = within_tenant(company) { row.documents.includes(:payments).to_a }
    cn, fee_inv = docs
    expect(cn).to have_attributes(kind: "credit_note", status: "issued", number: "CN-2026-000001", total: invoice.total, invoice_id: invoice.id,
                                  booking_id: booking.id, credit_applied: fee, reason: "Cancelled trips on booking #{booking.number} (full value)")
    expect(fee_inv).to have_attributes(kind: "invoice", status: "issued", number: "INV-2026-000002", total: fee, due_on: Date.current, booking_cancellation_id: row.id)
    expect(fee_inv.payments.sole).to have_attributes(method: "Credit note", amount: fee, credit_note_id: cn.id, reference: "CN-2026-000001")
    expect(within_tenant(company) { InvoiceLogItem.count }).to eq(0)
    expect(payment(booking)).to include(key: "refund_due", cancellation_money: [ hash_including(kind: "refund", amount: (invoice.total - fee).to_s) ])

    get accounting_api_v1_booking_cancellation_path(booking, row)
    expect(json[:data]).to include(log_items: [], note: a_string_starting_with("Convoy Invoices: Convoy made the credit note and the fee invoice"))
    expect(json.dig(:data, :documents)).to match([ hash_including(kind: "credit_note", number: "CN-2026-000001", in_log: false, text: "Credit note CN-2026-000001: #{Cancellations.money(invoice.total)}"),
                                                   hash_including(kind: "fee_invoice", number: "INV-2026-000002", paid: fee.to_s) ])
    # The credit is counted once: the booking invoice keeps only what was not applied to the fee invoice
    get statement_api_v1_finance_invoices_path(client_id: f[:google].id)
    expect(json.dig(:data, :rows).pluck(:type)).to contain_exactly("invoice", "invoice", "payment", "credit_note") # no "Credit note" payment row
    expect(json.dig(:data, :balance).to_d).to eq(fee - invoice.total)
    get summary_api_v1_finance_invoices_path(month: "2026-11")
    expect(json.dig(:data, :collected).to_d).to eq(invoice.total)
    expect(within_tenant(company) { ClientInvoices::Billable.call(month: Date.new(2026, 11, 1), client_id: f[:google].id) }).to be_empty
  end

  it "Convoy Invoices: billed after the trip and not invoiced makes no documents (the fee goes on the next invoice)" do
    within_tenant(company) { Client.find(f[:google].id).update!(payment_timing: "month") }
    booking = book("2026-11-03")
    approve(booking)
    row = cancel(booking)
    expect(row.fee).to be_positive
    expect(within_tenant(company) { row.documents.count }).to eq(0)
    get accounting_api_v1_booking_cancellation_path(booking, row)
    expect(json[:data]).to include(documents: [], note: a_string_starting_with("Enter these in your accounting software"))
  end

  it "Manual: a prepaid cancellation lists the credit note, the fee invoice and the refund; the refund item and Mark Refunded stay in sync" do
    manual!
    booking = book("2026-11-03")
    approve(booking)
    done(items.sole[:id], "INV-0100")
    invoice = within_tenant(company) { booking.reload.invoices.sole }
    pay(invoice.id, invoice.total)
    row = cancel(booking)
    refund = invoice.total - row.fee

    list = items
    expect(list.pluck(:kind)).to contain_exactly("credit_note", "fee_invoice", "refund")
    by = list.index_by { it[:kind] }
    expect(by["credit_note"]).to include(title: "Credit note for the cancelled trips on booking #{booking.number}", amount: invoice.total.to_s,
                                         lines: include("Against invoice INV-0100"), client_invoice: hash_including(status: "todo"))
    expect(by["fee_invoice"]).to include(title: "Cancellation fee invoice for booking #{booking.number}", amount: row.fee.to_s,
                                         lines: include("Apply the credit note to it: #{Cancellations.money(row.fee)}"))
    expect(by["refund"]).to include(title: "Refund #{Cancellations.money(refund)} to Google (booking #{booking.number})", needs_number: false, client_invoice: nil)
    get accounting_api_v1_booking_cancellation_path(booking, row)
    expect(json[:data]).to include(note: a_string_starting_with("Manual invoicing: these steps are in the Invoice Log"))
    expect(json.dig(:data, :documents).pluck(:in_log)).to eq([ true, true ])
    expect(json.dig(:data, :documents).last[:text]).to eq("Fee invoice (in the Invoice Log): #{Cancellations.money(row.fee)}, waiting in the Invoice Log")

    done(by["fee_invoice"][:id], "INV-0101") # paid from the credit note (still in the log)
    fee_inv = within_tenant(company) { ClientInvoice.find(by["fee_invoice"][:client_invoice][:id]) }
    expect(within_tenant(company) { fee_inv.reload.then { [ it.status, it.number, it.balance ] } }).to eq([ "issued", "INV-0101", 0 ])
    done(by["credit_note"][:id], "CN-0100")
    post api_v1_finance_invoice_log_undo_path(by["credit_note"][:id])
    expect(json.dig(:error, :code)).to eq("credit_applied")
    post api_v1_finance_invoice_log_undo_path(by["fee_invoice"][:id]) # takes the credit back
    expect(response).to have_http_status(:ok), response.body
    expect(within_tenant(company) { fee_inv.reload.then { [ it.status, it.number, it.balance ] } }).to eq([ "todo", nil, row.fee ])
    expect(within_tenant(company) { ClientInvoice.find(by["credit_note"][:client_invoice][:id]).credit_applied }).to eq(0)

    post mark_refunded_api_v1_booking_cancellation_path(booking, row), params: { reference: "FAST 991" }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(items("done").find { it[:kind] == "refund" }).to include(reference: "FAST 991", note: "Marked refunded on the booking")
    post api_v1_finance_invoice_log_undo_path(by["refund"][:id])
    expect(payment(booking)).to include(key: "refund_due")
    done(by["refund"][:id], "FAST 992")
    expect(payment(booking)).to include(cancellation_money: [ hash_including(kind: "refund", done: true, reference: "FAST 992") ])

    # Switching back to Convoy Invoices keeps the open items until they are ticked off
    patch invoicing_api_v1_finance_settings_path, params: { mode: "convoy" }, as: :json
    get api_v1_finance_invoice_log_summary_path
    expect(json[:data]).to include(manual: false, open_count: 1, shown: true)
  end

  it "Client Portal never shows the Invoice Log" do
    manual!
    member = within_tenant(company) { portal_user(f[:google], email: "mo@google.com", role: "super") }
    booking = book("2026-11-20")
    approve(booking)
    get api_v1_portal_booking_path(booking), headers: as(portal_token(member))
    expect(json.dig(:data, :payment)).to include(key: "not_invoiced", sub: "Invoice being prepared")
  end
end
