# Client Invoices: Record Payment, Credit Note (Manual invoicing: added to the Invoice Log, V3 F3) and Email (recorded) on an
# issued invoice; a credit note applied to an invoice as a payment (method "Credit note": cancellation fee invoices).
module ClientInvoices
  class Money < ApplicationService
    def initialize(invoice:, user:)
      @inv = invoice
      @user = user
    end

    def pay!(amount:, method: nil, paid_on: nil, reference: nil)
      issued!
      amount = amount.to_d
      raise Error.new("Enter the amount received for #{@inv.number}, more than S$0", field_code: "required", field: :amount) unless amount.positive?
      raise Error.new("#{money(amount)} is more than the #{money(@inv.balance)} still owed on #{@inv.number}. Enter #{money(@inv.balance)} or less", field: :amount) if amount > @inv.balance + 0.005
      raise Error.new("Pick how it was paid: #{ClientInvoicePayment::METHODS.join(', ')}", field_code: "required", field: :method) unless ClientInvoicePayment::METHODS.include?(method)

      @inv.payments.create!(paid_on: paid_on.presence || Date.current, amount:, method:, reference:, recorded_by: @user)
    end

    def credit!(amount:, reason:)
      issued!
      amount = amount.to_d
      raise Error.new("Enter the credit amount for #{@inv.number}, more than S$0", field_code: "required", field: :amount) unless amount.positive?
      raise Error.new("A credit of #{money(amount)} is more than the #{money(@inv.balance)} still owed on #{@inv.number}. Enter #{money(@inv.balance)} or less", field: :amount) if amount > @inv.balance + 0.005
      raise Error.new("Enter the reason for this credit note, for example \"Trip cancelled by the client\"", field_code: "required", field: :reason) if reason.to_s.strip.empty?

      ClientInvoice.transaction do
        cn = self.class.credit_note!(@inv, amount:, reason: reason.squish, user: @user)
        Issue.call(invoice: cn, user: @user, title: "Credit note for #{@inv.number} (#{cn.reason})")
      end
    end

    # A credit note against an invoice, not issued yet (ClientInvoices::Issue numbers it or adds it to the Invoice Log).
    def self.credit_note!(inv, amount:, reason:, user:, **extra)
      ClientInvoice.create!(company_id: inv.company_id, kind: "credit_note", status: "draft", invoice: inv, client: inv.client,
                            client_site: inv.client_site, bill_to_name: inv.bill_to_name, bill_to_uen: inv.bill_to_uen,
                            bill_to_address: inv.bill_to_address, attention: inv.attention, terms_days: 0, subtotal: amount, total: amount, reason:,
                            created_by: (user if user.is_a?(User)), gst_on: false, gst_mode: inv.gst_mode, **{ booking: inv.booking }.merge(extra))
    end

    # Pay this invoice from a credit note (a cancellation fee invoice from the credit for the cancelled trips): as much as
    # both have left. The credit note's credit_applied keeps it counted once (ClientInvoice#credited).
    def apply_credit!(credit_note)
      issued!
      ClientInvoice.transaction do
        credit_note.lock!
        amount = [ @inv.balance, credit_note.unapplied ].min.round(2)
        next unless amount.positive?

        credit_note.update!(credit_applied: credit_note.credit_applied + amount)
        @inv.payments.create!(paid_on: Date.current, amount:, method: ClientInvoicePayment::CREDIT_NOTE, credit_note:, reference: credit_note.number,
                              recorded_by: (@user if @user.is_a?(User)))
      end
    end

    # Email: to / cc default to the billing people (To / CC). Nothing is sent yet; the send is recorded.
    def send!(to: nil, cc: nil)
      issued!
      people = (@inv.client_site&.own_billing? ? @inv.client_site : @inv.client).billing_contacts.select(&:email)
      to = Array(to).compact_blank.presence || people.select(&:send_to?).map(&:email)
      cc = Array(cc).compact_blank.presence || people.select(&:send_cc?).map(&:email)
      raise Error.new("There is nobody to send #{@inv.number} to. Enter an email in To, or tick To for a person in Billing Details", field_code: "required", field: :to) if to.empty?

      @inv.sends.create!(to_emails: to, cc_emails: cc, sent_by: @user)
    end

    private

    def issued!
      raise Error.new("#{@inv.number || 'This invoice'} is #{@inv.todo? ? 'still to do in the Invoice Log' : @inv.status}. Only an issued invoice can take payments, credit notes or emails", code: "not_issued") unless @inv.invoice? && @inv.issued?
    end

    def money(v) = MailFormat.sgd(v)
  end
end
