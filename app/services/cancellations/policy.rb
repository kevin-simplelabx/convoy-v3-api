# Which cancellation policy applies (V3 F1): a booking's copy taken when it was submitted, else (older bookings) its
# client's policy now; a client's own policy, else the company's; the company's, else Cancellations::DEFAULT.
#   Cancellations::Policy.for_booking(booking) -> Resolved (tiers, source booking | client | company | default)
#   Cancellations::Policy.copy_to!(booking)    -> the booking's copy of its client's policy (at submission)
module Cancellations
  module Policy
    # source: where the tiers come from; copied: the booking has its own copy (false: an older booking, the client's now).
    Resolved = Data.define(:tiers, :source, :copied) do
      def text(gst: false) = Cancellations.policy_text(tiers, gst:)
    end

    module_function

    def company_record = CancellationPolicy.for_company.includes(:tiers).first

    def company
      record = company_record
      Resolved.new(tiers: record&.tiers&.any? ? record.rules : DEFAULT, source: record&.tiers&.any? ? "company" : "default", copied: false)
    end

    def for_client(client)
      own = client&.cancellation_policy
      return Resolved.new(tiers: own.rules, source: "client", copied: false) if own&.tiers&.any?

      company
    end

    def for_booking(booking)
      copy = booking.cancellation_policy
      return Resolved.new(tiers: copy.rules, source: "booking", copied: true) if copy&.tiers&.any?

      for_client(booking.client)
    end

    def own?(client) = client.cancellation_policy&.tiers&.any? || false

    def copy_to!(booking)
      tiers = for_client(booking.client).tiers
      policy = booking.create_cancellation_policy!
      tiers.each_with_index { |t, i| policy.tiers.create!(company_id: booking.company_id, **Save.attributes(t, i)) }
      policy
    end

    # { own, source, text, tiers: [{ when, hours, fee, value, text }] } for the policy dialogs and cards.
    def as_json(resolved, gst:, own: nil)
      { own:, source: resolved.source, copied: resolved.copied, text: resolved.text(gst:),
        tiers: resolved.tiers.map { { when: it.day? ? "day" : "hours", hours: it.hours, fee: it.amount? ? "amount" : "pct",
                                      value: it.amount? ? it.amount : it.pct, text: Cancellations.tier_text(it) } } }.compact
    end
  end
end
