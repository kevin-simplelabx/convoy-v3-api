# Mark Refunded / Mark Received on a prepaid cancellation (V3 F2; prototype bpMark): the refund left after the
# cancellation fee was paid back, or the fee still due was received. Who, when and the reference are kept; the payment
# status follows (Refund Due → Refunded, Balance Due → Paid). Xero stays manual: nothing is sent anywhere.
# V3 F3: Mark Refunded also ticks off the cancellation's open Refund item in the Invoice Log (and the other way round,
# InvoiceLog::MarkDone). A fee carried on a cancellation fee invoice is collected there (Record Payment), not here.
module Bookings
  class MarkCancellationMoney < ApplicationService
    KINDS = { "refunded" => %i[refund_amount refunded_at refunded_by refund_reference],
              "received" => %i[due_amount settled_at settled_by settled_reference] }.freeze

    def initialize(cancellation:, kind:, user:, reference: nil, at: Time.current)
      @cancellation = cancellation
      @kind = kind.to_s
      @user = user
      @reference = reference.to_s.squish.presence
      @at = at
    end

    def call
      amount, at, by, ref = KINDS.fetch(@kind)
      @cancellation.with_lock do
        raise Error, "Only a confirmed cancellation of a prepaid booking has money to settle. Confirm the cancellation first" unless @cancellation.done? && !@cancellation.paid_amount.nil?
        raise Error, @kind == "refunded" ? "There is no refund on this cancellation, so nothing to mark" : "Nothing is due on this cancellation, so nothing to mark" unless @cancellation[amount].positive?
        raise Error.new(@kind == "refunded" ? "Already marked refunded" : "Already marked received", code: "already_marked") if @cancellation[at]
        if @kind == "received" && (fee = @cancellation.documents.find { it.invoice? && it.issued? })
          raise Error.new("The fee is on invoice #{fee.number}: record the payment there", code: "on_invoice")
        end

        @cancellation.update!(at => @at, by => @user, ref => @reference)
        tick_refund_items! if @kind == "refunded"
      end
      @cancellation
    end

    private

    def tick_refund_items!
      @cancellation.log_items.select { it.refund? && it.open? }.each do |item|
        item.update!(status: "done", done_by: @user, done_at: @at, reference: @reference, note: "Marked refunded on the booking")
      end
    end
  end
end
