# Client Invoices > the invoice dialog on a draft: bill-to, attention, PO, date, terms, notes, GST mode (draft only),
# manual lines (the whole list), lines removed (their runs go back to Ready to Invoice), cancellation fees billed or
# waived (Waive needs the reason, kept with who and when; Bill It undoes it). Then Issue (numbered; Manual invoicing: Add to
# Invoice Log, V3 F3), Void (issued with no payments: runs go back) or delete the draft.
module ClientInvoices
  class Edit < ApplicationService
    FIELDS = %i[bill_to_name bill_to_uen bill_to_address attention po issued_on terms_days notes gst_mode].freeze

    def initialize(invoice:, user:)
      @inv = invoice
      @user = user
    end

    def update(params)
      raise Error.new("#{@inv.number || 'This invoice'} is #{@inv.status}, so it cannot be changed any more. Only drafts can be edited. Use a credit note to correct an issued invoice", code: "not_draft") unless @inv.draft?

      ClientInvoice.transaction do
        @inv.update!(params.slice(*FIELDS))
        @inv.lines.where(id: Array(params[:remove_line_ids])).where.not(source: "manual").destroy_all if params.key?(:remove_line_ids)
        save_manual(params[:manual_lines]) if params.key?(:manual_lines)
        edit_lines(params[:lines]) if params.key?(:lines)
        waive(params[:waivers]) if params.key?(:waivers)
        @inv.lines.reset
        @inv.recalculate!
      end
      @inv
    end

    def issue!
      raise Error.new("#{@inv.number || 'This invoice'} is already #{@inv.status}. Only a draft can be issued", code: "not_draft") unless @inv.draft?
      raise Error.new("This draft has no lines. Add a line for the trip or the work billed, then issue it", field_code: "required", field: :lines) if @inv.lines.empty?
      raise Error.new("Enter who the invoice is billed to. The Bill To name is empty", field_code: "required", field: :bill_to_name) if @inv.bill_to_name.blank?

      Issue.call(invoice: @inv, user: @user, date: @inv.issued_on || Date.current)
    end

    def void!
      raise Error.new("#{@inv.number || 'This invoice'} is #{@inv.status}. Only an issued invoice can be voided", code: "not_issued") unless @inv.issued? && @inv.invoice?
      raise Error.new("#{@inv.number} has payments recorded, so it cannot be voided. Issue a credit note for it instead", code: "has_payments") if @inv.payments.any?

      ClientInvoice.transaction do
        @inv.update!(status: "void", voided_at: Time.current, voided_by: @user, audit_comment: "Voided")
        ClientInvoiceLineRun.where(client_invoice_line_id: @inv.lines.select(:id)).update_all(active: false) # rubocop:disable Rails/SkipsModelValidations
      end
      @inv
    end

    def destroy!
      raise Error.new("#{@inv.number || 'This invoice'} is #{@inv.status}, so it cannot be deleted. Only a draft can be deleted. Void it, or issue a credit note", code: "not_draft") unless @inv.draft?

      @inv.destroy!
    end

    private

    TEXT = %i[ref description details period_text].freeze

    # The whole list of waived cancellation fees: [{ run_id, reason }]; a fee not listed is billed (Bill It).
    def waive(list)
      reasons = Array(list).to_h { |w| w = w.to_h.symbolize_keys; [ w[:run_id].to_i, w[:reason].to_s.squish ] }
      raise Error.new("Enter why this cancellation fee is waived. The reason is empty for one of the fees", field_code: "required", field: :waivers) if reasons.values.any?(&:empty?)

      runs = @inv.runs.where(client_invoice_lines: { source: "late_cancel" }).to_a
      raise ActiveRecord::RecordNotFound unless (reasons.keys - runs.map(&:id)).empty?

      runs.each do |r|
        why = reasons[r.id]
        if why.nil? then r.update!(waived: false, waive_reason: nil, waived_by: nil, waived_at: nil)
        elsif !r.waived || r.waive_reason != why then r.update!(waived: true, waive_reason: why, waived_by: @user, waived_at: Time.current)
        end
      end
    end

    # Trip and late cancellation lines as typed on the draft: Trip ID, description, period, details; a trip line's amount and
    # quantity too (kept; the unit price goes, it no longer adds up). An empty amount goes back to the runs' total. A late
    # cancellation line's amount always comes from its runs ("From runs").
    def edit_lines(list)
      Array(list).each do |l|
        l = l.to_h.symbolize_keys
        line = @inv.lines.where.not(source: "manual").find(l[:id])
        line.assign_attributes(l.slice(*TEXT).transform_values { it.to_s.strip })
        if line.from_trip? && l.key?(:amount)
          if l[:amount].blank?
            line.assign_attributes(amount_overridden: false, unit_price: line.billed_runs.map(&:amount).uniq.one? ? line.billed_runs.first.amount : nil)
          else
            line.assign_attributes(amount_overridden: true, amount: l[:amount].to_d, quantity: (l[:quantity].presence || line.quantity).to_d, unit_price: nil)
          end
        end
        line.save!
      end
    end

    def save_manual(list)
      @inv.lines.from_manual.destroy_all
      next_pos = @inv.lines.maximum(:position).to_i
      Array(list).each do |l|
        l = l.to_h.symbolize_keys
        qty = (l[:quantity].presence || 1).to_d
        amount = l[:amount].presence&.to_d || (qty * l[:unit_price].to_d)
        @inv.lines.create!(source: "manual", ref: l[:ref].presence, description: l[:description], details: l[:details], period_text: l[:period_text],
                           quantity: qty, unit_price: l[:unit_price].presence, amount:, position: next_pos += 1)
      end
    end
  end
end
