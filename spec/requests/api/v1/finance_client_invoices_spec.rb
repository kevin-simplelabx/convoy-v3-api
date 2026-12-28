require "rails_helper"

# Finance > Client Invoices: Ready to Invoice, cancellation fees by the client's policy (V3 F1), drafts, Issue (numbered), Void (runs go back), Invoice Now.
RSpec.describe "Finance client invoices" do
  let(:company) { create(:company) }
  let!(:data) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9)
      google = create(:client, name: "Google", uen: "200817984R", billing_address: "70 Pasir Panjang Road")
      trip = create(:trip, client: google, title: "Office Shuttle", days: [ 1, 2, 3, 4, 5 ], end_mode: "never", starts_on: Date.new(2026, 10, 1))
      adhoc = create(:trip, client: google, title: "Airport Run", starts_on: Date.new(2026, 11, 20))
      occ = ->(t, day, **attrs) do
        date = Date.new(2026, t == adhoc ? 11 : 10, day)
        TripOccurrence.create!({ trip: t, client: google, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8),
                                 ends_at: date.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "T#{t.id}-#{day}", price: 120, run_key: "k#{day}" }.merge(attrs))
      end
      { google:, trip:, adhoc:,
        runs: [ occ.(trip, 6), occ.(trip, 7), occ.(trip, 8, price: 0),
                occ.(trip, 9, issue_raised_at: Time.current, issue_reason: "Late"),
                occ.(trip, 12, status: "cancelled", cancelled_at: Date.new(2026, 10, 12).in_time_zone.change(hour: 6), cancelled_by_client: true),
                occ.(trip, 13, status: "cancelled", cancelled_at: Date.new(2026, 10, 10).in_time_zone, cancelled_by_client: true),
                occ.(trip, 14, status: "cancelled", cancelled_at: Date.new(2026, 10, 14).in_time_zone.change(hour: 7)),
                occ.(adhoc, 20, price: 300) ] }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(create(:user, company:, name: "Marcus Lim", permissions: %w[finance]))
  end

  it "lists what is ready, drafts the month, waives a cancellation fee with a reason, issues and voids" do
    get ready_api_v1_finance_invoices_path, params: { month: "2026-10" }
    row = json[:data].first
    # the 12th: cancelled 2 hours before = Full, on the day (S$130.80 incl. GST = S$120.00 before GST); the 13th: 3 days before = free
    expect(row).to include(name: "Google", runs: 2, cancellation_fees: 1, amount: "360.0", drafts_open: 0)
    expect(row[:blocked].map { |b| b[:reason] }).to eq([ "No client price on the trip", "An issue is raised on this run" ])

    post api_v1_finance_invoices_path, params: { client_id: data[:google].id, month: "2026-10" }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    inv = json[:data]
    expect(inv).to include(status: "draft", number: nil, bill_to_name: "Google", terms_days: 30, gst_on: true, subtotal: "360.0", gst: "32.4", total: "392.4")
    expect(inv[:lines].map { |l| [ l[:source], l[:quantity], l[:unit_price], l[:amount] ] })
      .to eq([ [ "trip", "2.0", "120.0", "240.0" ], [ "late_cancel", "1.0", "120.0", "120.0" ] ])

    expect(inv[:lines].second[:description]).to eq("Cancellation fee, 12 Oct 8:00\u00a0AM trip, Full, on the day (Office Shuttle)")
    late_run = inv[:lines].second[:runs].first[:id]
    expect(inv[:lines].second[:runs].first).to include(cancelled_hours_before: 2, fee_text: "Full, on the day") # 08:00 run cancelled at 06:00
    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { waivers: [ { run_id: late_run, reason: "" } ] } }, as: :json
    expect(json.dig(:error, :message)).to eq("Enter why this cancellation fee is waived. The reason is empty for one of the fees")
    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { waivers: [ { run_id: late_run, reason: "Client goodwill" } ], po: "PO-77",
                                                                      manual_lines: [ { ref: "ERP-OCT", description: "ERP charges", amount: 15 } ] } }, as: :json
    expect(json[:data]).to include(po: "PO-77", subtotal: "255.0", total: "277.95")
    expect(json[:data][:lines].last).to include(source: "manual", ref: "ERP-OCT", amount: "15.0")
    expect(json[:data][:lines].second[:runs].sole).to include(waived: true, waive_reason: "Client goodwill", waived_by: "Marcus Lim", waived_at: be_present)

    trip_line, late_line = inv[:lines].first(2).map { it[:id] }
    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { lines: [ { id: trip_line, ref: "TID-9", description: "Office Shuttle (Oct)", period_text: "Oct 2026",
                                                                                 details: "Route A", quantity: 1, amount: 200 },
                                                                               { id: late_line, description: "Late cancel", amount: 999 } ] } }, as: :json
    lines = json.dig(:data, :lines)
    expect(lines.first).to include(ref: "TID-9", description: "Office Shuttle (Oct)", period_text: "Oct 2026", details: "Route A", quantity: "1.0",
                                   amount: "200.0", unit_price: nil, amount_overridden: true, runs_amount: "240.0")
    expect(lines.second).to include(description: "Late cancel", amount: "0.0", amount_overridden: false) # from runs (waived)
    expect(json[:data]).to include(subtotal: "215.0")
    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { lines: [ { id: trip_line, amount: "" } ] } }, as: :json # back to the runs
    expect(json.dig(:data, :lines, 0)).to include(amount: "240.0", unit_price: "120.0", amount_overridden: false)
    expect(json[:data]).to include(subtotal: "255.0", total: "277.95")

    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { waivers: [] } }, as: :json # Bill It
    expect(json[:data][:lines].second[:runs].sole).to include(waived: false, waive_reason: nil)
    expect(json[:data]).to include(subtotal: "375.0")
    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { waivers: [ { run_id: late_run, reason: "Client goodwill" } ] } }, as: :json
    expect(json[:data]).to include(subtotal: "255.0", total: "277.95")

    get ready_api_v1_finance_invoices_path, params: { month: "2026-10" }
    expect(json[:data].first).to include(runs: 0, cancellation_fees: 0, drafts_open: 1)

    post issue_api_v1_finance_invoice_path(inv[:id])
    expect(json[:data]).to include(status: "issued", number: "INV-2026-000001", issued_on: "2026-11-02", due_on: "2026-12-02", display_status: "issued", balance: "277.95")
    patch api_v1_finance_invoice_path(inv[:id]), params: { invoice: { po: "X" } }, as: :json
    expect(json.dig(:error, :message)).to eq("INV-2026-000001 is issued, so it cannot be changed any more. Only drafts can be edited. Use a credit note to correct an issued invoice")

    post void_api_v1_finance_invoice_path(inv[:id])
    expect(json[:data]).to include(status: "void")
    get ready_api_v1_finance_invoices_path, params: { month: "2026-10" }
    expect(json[:data].first).to include(runs: 2, cancellation_fees: 1)
  end

  it "invoices a one-off trip before it runs" do
    get ad_hoc_api_v1_finance_invoices_path
    expect(json[:data].first).to include(title: "Airport Run", amount: "300.0", done: false)

    post api_v1_finance_invoices_path, params: { trip_id: data[:adhoc].id }, as: :json
    expect(json[:data]).to include(trip_id: data[:adhoc].id, total: "327.0", period_from: "2026-11-20")
    get ad_hoc_api_v1_finance_invoices_path
    expect(json[:data]).to eq([])
  end

  it "keeps billing details on the client" do
    patch api_v1_finance_billing_path(data[:google]), params: { billing: { payment_terms_days: 14,
                                                                          billing_contacts: [ { name: "AP", email: "ap@google.com" } ] } }, as: :json
    expect(json[:data]).to include(terms_days: 14, billing_contacts: [ hash_including(email: "ap@google.com", send_as: "to") ],
                                   cancellation_policy: { own: false, text: a_string_starting_with("Free if cancelled 48 hours or more before pick-up") })

    # Billing Name: the legal name on invoices (blank = the client's name).
    patch api_v1_finance_billing_path(data[:google]), params: { billing: { billing_name: "Google Asia Pacific Pte. Ltd." } }, as: :json
    expect(json[:data]).to include(name: "Google", billing_name: "Google Asia Pacific Pte. Ltd.", bill_name: "Google Asia Pacific Pte. Ltd.")
    post api_v1_finance_invoices_path, params: { client_id: data[:google].id, month: "2026-10" }, as: :json
    expect(json.dig(:data, :bill_to_name)).to eq("Google Asia Pacific Pte. Ltd.")
  end

  it "records payments and a credit note, and reports owed, aging and the statement" do
    post api_v1_finance_invoices_path, params: { client_id: data[:google].id, month: "2026-10" }, as: :json
    id = json.dig(:data, :id)
    post payments_api_v1_finance_invoice_path(id), params: { amount: 10, method: "PayNow" }, as: :json
    expect(json.dig(:error, :message)).to eq("This invoice is draft. Only an issued invoice can take payments, credit notes or emails")
    post issue_api_v1_finance_invoice_path(id) # 392.40 due 2 Dec

    post payments_api_v1_finance_invoice_path(id), params: { amount: 500, method: "PayNow" }, as: :json
    expect(json.dig(:error, :message)).to eq("S$500.00 is more than the S$392.40 still owed on INV-2026-000001. Enter S$392.40 or less")
    post payments_api_v1_finance_invoice_path(id), params: { paid_on: "2026-11-02", amount: 200, method: "PayNow", reference: "TX1" }, as: :json
    post credit_note_api_v1_finance_invoice_path(id), params: { amount: 92.4, reason: "Late bus on 6 Oct" }, as: :json
    expect(json[:data]).to include(paid: "200.0", credited: "92.4", balance: "100.0", display_status: "partly_paid")
    expect(json.dig(:data, :credit_notes, 0)).to include(number: "CN-2026-000001", total: "92.4")

    post send_api_v1_finance_invoice_path(id), as: :json
    expect(json.dig(:error, :message)).to eq("There is nobody to send INV-2026-000001 to. Enter an email in To, or tick To for a person in Billing Details")
    post send_api_v1_finance_invoice_path(id), params: { to: [ "ap@google.com" ] }, as: :json
    expect(json.dig(:data, :sends, 0)).to include(to: [ "ap@google.com" ], cc: [])

    get summary_api_v1_finance_invoices_path
    expect(json[:data]).to include(owed: "100.0", owed_count: 1, overdue: "0.0", overdue_count: 0, invoiced: "392.4", collected: "200.0")
    expect(json.dig(:data, :aging, 0)).to include(key: "current", amount: "100.0", count: 1)
    within_tenant(company) { ClientInvoice.find(id).update_column(:due_on, Date.new(2026, 11, 1)) } # past its due date
    get summary_api_v1_finance_invoices_path
    expect(json[:data]).to include(overdue: "100.0", overdue_count: 1)
    get clients_api_v1_finance_invoices_path
    expect(json[:data].sole).to include(name: "Google", balance: "100.0", invoices: 1, overdue: 1, pay_day_text: nil)
    within_tenant(company) { data[:google].update!(pay_day: 15) }
    get clients_api_v1_finance_invoices_path
    expect(json[:data].sole).to include(pay_day_text: "Usually pays on the 15th of the following month")
    within_tenant(company) { ClientInvoice.find(id).update_column(:due_on, Date.new(2026, 12, 2)) }

    get statement_api_v1_finance_invoices_path, params: { client_id: data[:google].id }
    expect(json.dig(:data, :rows).map { |r| r.values_at(:type, :text, :charge, :credit, :balance) })
      .to eq([ [ "invoice", "Invoice INV-2026-000001", "392.4", "0.0", "392.4" ], [ "payment", "Payment for INV-2026-000001, TX1", "0.0", "200.0", "192.4" ],
               [ "credit_note", "Credit note CN-2026-000001", "0.0", "92.4", "100.0" ] ])

    get api_v1_finance_invoices_path, params: { tab: "credit_notes" }
    expect(json[:meta][:counts]).to include(unpaid: 1, credit_notes: 1)
    expect(json[:data].sole).to include(number: "CN-2026-000001", invoice_number: "INV-2026-000001")

    get api_v1_finance_documents_path, params: { type: "invoice,school_invoice" }
    expect(json[:data].map { it[:number] }).to eq([ "INV-2026-000001" ])
    get api_v1_finance_documents_path, params: { q: "late bus" } # a credit note's reason
    expect(json[:data].map { it[:number] }).to eq([ "CN-2026-000001" ])
    get api_v1_finance_documents_path, params: { q: "tx1" } # a payment reference
    expect(json[:data].map { it[:number] }).to eq([ "INV-2026-000001" ])
  end
end
