# Issue an invoice or credit note the way the company invoices (V3 F3, Finance Settings > How You Invoice):
# - Convoy Invoices: numbered now (Finance::Numbering, inside the caller's transaction so a failed save gives the number
#   back: numbers stay gap-free and unique under concurrency) and issued;
# - Manual: status todo (no number; never counts as invoiced or paid) and an Invoice Log item for finance to make it in
#   their own software (Client Invoices button "Add to Invoice Log").
#   ClientInvoices::Issue.call(invoice:, user:, title:, date:, due_on:, sub:, lines:) -> ClientInvoice
module ClientInvoices
  class Issue < ApplicationService
    def initialize(invoice:, user:, title: nil, date: Date.current, due_on: nil, sub: nil, lines: nil, audit: nil, settings: FinanceSetting.current)
      @inv = invoice
      @user = user
      @title = title
      @date = date
      @due_on = due_on
      @sub = sub
      @lines = lines
      @audit = audit
      @settings = settings
    end

    def call
      ClientInvoice.transaction do
        due = @inv.invoice? ? (@due_on || @date + @inv.terms_days) : nil
        if @settings.invoicing_manual?
          @inv.update!(status: "todo", issued_on: @date, due_on: due, number: nil, audit_comment: "Added to the Invoice Log")
          InvoiceLog.add_invoice!(@inv, title: @title || default_title, sub: @sub, lines: @lines, user: @user)
        else
          type = @inv.credit_note? ? "cn" : "inv"
          @inv.update!(status: "issued", issued_on: @date, due_on: due, number: Finance::Numbering.next!(type, date: @date, settings: @settings),
                       issued_at: Time.current, issued_by: (@user if @user.is_a?(User)), audit_comment: @audit || "Issued")
        end
      end
      @inv
    end

    private

    # "Invoice Changi Airport Group, Nov 2026" / "Credit note for INV-2026-000004 (Goodwill credit)"
    def default_title
      return "Credit note #{@inv.bill_to_name}#{" against #{@inv.invoice.number || 'an invoice in the log'}" if @inv.invoice}" if @inv.credit_note?

      [ "Invoice #{@inv.bill_to_name}", @inv.period_label ].compact.join(", ")
    end
  end
end
