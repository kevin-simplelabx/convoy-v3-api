# School Finance › Documents (port of docsVals; Finance › Documents reads the same rows): the invoices, credit notes,
# debit notes, receipts and operator Payment Vouchers of the schools given, newest first, by type, payer (a family or the
# school; a receipt shows under every payer whose bill it paid) and search, each with its status and the documents it
# links to. Filtered and paged in SQL (DocumentList); #rows builds only the page.
module SchoolBills
  class Documents < ApplicationService
    TYPES = { "inv" => "Invoice", "cn" => "Credit Note", "dn" => "Debit Note", "rcp" => "Receipt", "pv" => "Payment Voucher" }.freeze

    def initialize(schools, type: nil, payer: nil, q: nil, today: Date.current)
      @schools = schools
      @list = DocumentList.new(schools:, types: TYPES.keys, type:, payer:, q:)
      @today = today
    end

    # { scope: the documents (a relation to page; load the page with #rows), counts (whole list), payers }
    def call = { scope: @list.rows, counts: @list.counts(all: true), payers: @list.payers }

    # The page's documents in full, in the order of the page.
    def rows(records)
      built = rows_for(records.map { [ it["src"], it["id"] ] }).index_by { [ it[:src], it[:id] ] }
      records.map { built.fetch([ it["src"], it["id"] ]).except(:src, :payer_keys, :search) }
    end

    # Built rows (with src, payer_keys, search) of [[src, id], …], in no set order.
    def rows_for(keys) = build(keys.group_by(&:first).transform_values { |ks| ks.map(&:last) })

    def self.payer_key(payer, family_id) = payer == "school" ? "school" : "family:#{family_id}"

    private

    def build(ids)
      out = []
      if ids["bill"]
        bills = SchoolBill.issued.where(id: ids["bill"]).includes(:school, :family, :lines, :waivers, payments: :receipt, notes: []).to_a
        policies = Calc.policies(bills.map(&:school_id).uniq, today: @today)
        out += bills.map { invoice(it, Calc.call(it, policy: policies[it.school_id], today: @today)) }
      end
      out += SchoolDocument.where(id: ids["doc"]).includes(:school, :school_bill, :applied_bill, payments: :school_bill).map { doc(it) } if ids["doc"]
      out += SchoolPayout.where(id: ids["voucher"]).includes(:school, :operator, :payments, :adjustments).map { voucher(it) } if ids["voucher"]
      out
    end

    def invoice(b, c)
      key = Documents.payer_key(b.payer, b.family_id)
      receipts = b.payments.reject(&:voided?).filter_map { it.receipt&.number }
      links = [ (c.paid.positive? ? "Paid S$#{format('%.2f', c.paid)}" : nil), *receipts, *b.notes.reject(&:voided?).map(&:number) ].compact
      { src: "bill", type: "inv", id: b.id, number: b.number, date: b.issued_on, school_id: b.school_id, school: b.school.name, to: b.to_name, amount: b.total,
        status: c.status, tone: c.tone, links: links.join(", "), payer_key: key, payer_keys: [ key ], search: [ b.number, b.to_name ] }
    end

    def voucher(p)
      key = "operator:#{p.operator_id}"
      { src: "voucher", type: "pv", id: p.id, number: p.voucher_number, date: p.voucher_on, school_id: p.school_id, school: p.school.name, to: p.operator.name,
        amount: p.paid_amount, status: SchoolPay.voucher_status(p), tone: "neutral", links: "#{p.month.strftime('%b %Y')} route pay#{" | Invoice #{p.invoice_number}" if p.invoice_number}",
        payer_key: key, payer_keys: [ key ], search: [ p.voucher_number, p.operator.name, p.invoice_number ] }
    end

    def doc(d)
      key = d.receipt? ? nil : Documents.payer_key(d.payer, d.family_id)
      keys = d.receipt? ? d.payments.map { Documents.payer_key(it.school_bill.payer, it.school_bill.family_id) }.uniq : [ key ]
      links = d.receipt? ? "Pays #{d.payments.map { it.school_bill.number }.uniq.join(', ')}" : "For #{d.school_bill&.number}"
      { src: "doc", type: d.doc_type, id: d.id, number: d.number, date: d.issued_on, school_id: d.school_id, school: d.school.name, to: d.bill_to, amount: d.total,
        status: d.status_text, tone: d.voided? ? "neutral" : { "cn" => "warning", "dn" => "info", "rcp" => "success" }[d.doc_type], links:,
        can_void: d.receipt? && !d.voided?, payer_key: key, payer_keys: keys, search: [ d.number, d.bill_to, d.reason, d.reference ] }
    end
  end
end
