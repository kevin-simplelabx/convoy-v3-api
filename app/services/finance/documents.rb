# Finance > Documents: every document issued across the company, newest first: client invoices and credit notes, operator
# payment notices, and the School Bus documents of the schools the user may open (bills, credit and debit notes, receipts,
# payment vouchers; one school with school_id). `type` takes one or more types (the Invoices chip sends invoice,school_invoice);
# `q` matches the number, who it is to, a credit note's reason, a reference and the school. Filtered and paged in SQL
# (DocumentList); #rows builds only the page.
module Finance
  class Documents < ApplicationService
    TYPES = { "invoice" => "Invoice", "credit_note" => "Credit Note", "payment_notice" => "Payment Notice", "school_invoice" => "School Bus Invoice",
              "school_credit_note" => "School Bus Credit Note", "debit_note" => "Debit Note", "receipt" => "Receipt",
              "payment_voucher" => "Payment Voucher" }.freeze
    SCHOOL_TYPES = DocumentList::SCHOOL_TYPES

    def initialize(type: nil, q: nil, schools: School.none)
      @schools = schools.to_a
      @list = DocumentList.new(schools: @schools, types: TYPES.keys, company: true, type:, q:)
    end

    # { scope: the documents (a relation to page; load the page with #rows), counts per type (whole list) }
    def call = { scope: @list.rows, counts: @list.counts }

    # The page's documents in full, in the order of the page.
    def rows(records)
      by = records.group_by { it["src"] }.transform_values { |rs| rs.map { it["id"] } }
      built = (invoices(by["invoice"]) + notices(by["notice"]) + school_docs(records.select { it["school_id"] })).index_by { [ it[:src], it[:id] ] }
      records.map { built.fetch([ it["src"], it["id"] ]).except(:src) }
    end

    private

    def invoices(ids)
      return [] unless ids

      ClientInvoice.where(id: ids).includes(:payments, :credit_notes).map do |i|
        { src: "invoice", type: i.kind, id: i.id, number: i.number, date: i.issued_on, to: i.bill_to_name, amount: i.total,
          status: i.credit_note? ? i.status : i.display_status }
      end
    end

    def notices(ids)
      return [] unless ids

      OperatorPayBatchOperator.where(id: ids).includes(:operator, :lines, :payments, :operator_pay_batch).map do |bo|
        { src: "notice", type: "payment_notice", id: bo.id, number: bo.notice_number, date: bo.operator_pay_batch.pay_date, to: bo.operator.name,
          amount: bo.total, status: notice_status(bo), batch_id: bo.operator_pay_batch_id }
      end
    end

    # The School Bus rows, built as School Finance builds them.
    def school_docs(records)
      return [] if records.empty?

      SchoolBills::Documents.new(@schools).rows_for(records.map { [ it["src"], it["id"] ] }).map do |d|
        d.slice(:src, :id, :number, :date, :to, :amount, :status, :school_id, :school).merge(type: SCHOOL_TYPES.fetch(d[:type]), school_type: d[:type])
      end
    end

    def notice_status(bo)
      return "paid" if bo.left <= 0

      bo.paid.positive? ? "part_paid" : "issued"
    end
  end
end
