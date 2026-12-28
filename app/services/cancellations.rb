# Cancellations (V3 F1, decided 07/12/2026; prototype logic/cancel.js): one rule set for Convoy OS, the Client Portal and
# the Convoy App. A policy is a list of tiers: "less than X hours before pick-up" or "on the day of the trip", charging a %
# of the trip price (incl. GST) or a fixed S$ fee (entered incl. GST). The matching tier with the smallest window wins;
# earlier than every tier is free. Fees are measured at the time the customer asked. The word is always "cancellation fee".
# Pure rules here (no database); the policy records are in CancellationPolicy, resolved by Cancellations::Policy.
module Cancellations
  Tier = Data.define(:hours, :day, :pct, :amount) do
    def self.hours(hours, pct: nil, amount: nil) = new(hours:, day: false, pct:, amount:)
    def self.on_the_day(pct: nil, amount: nil) = new(hours: nil, day: true, pct:, amount:)

    def day? = day
    def amount? = !amount.nil?
  end

  # GST from Finance Settings: on, rate (%), mode excl (prices before GST) | incl.
  Gst = Data.define(:on, :rate, :mode) do
    def self.current
      s = FinanceSetting.current
      new(on: s.gst_on, rate: s.gst_rate.to_d, mode: s.gst_mode)
    end

    def self.off = new(on: false, rate: 9.to_d, mode: "excl")

    def on? = on
    def added? = on && mode != "incl"
    # A price as it is before GST (prototype gstOf(x).sub): prices quoted incl. GST lose their GST part, else unchanged.
    def before_gst(amount)
      a = Cancellations.r2(amount)
      on && mode == "incl" ? Cancellations.r2(a - Cancellations.r2(a * rate / (100 + rate))) : a
    end
  end

  # fee (incl. GST), tier (nil = free), text ("50%, less than 48 hours before"), free, hours (whole hours before pick-up).
  Fee = Data.define(:fee, :tier, :text, :free, :hours)
  # ok, mode now (not confirmed: cancels at once, free) | request (confirmed) | no, why done | live | cancelled | requested.
  Can = Data.define(:ok, :mode, :why)
  # billing none | next_invoice | refund | refund_full | due; refund and due amounts.
  Billing = Data.define(:billing, :refund, :due)

  DEFAULT = [ Tier.hours(48, pct: 50), Tier.on_the_day(pct: 100) ].freeze
  MONTHS = %w[Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec].freeze

  module_function

  def r2(x) = x.to_d.round(2)
  def money(x) = MailFormat.money(r2(x))
  def hours_text(h) = h == 1 ? "1 hour" : "#{h} hours"

  # A price as the customer pays it: GST added when on and prices are quoted before GST.
  def incl(amount, gst) = gst&.added? ? r2(amount.to_d * (1 + (gst.rate / 100))) : r2(amount)
  # An amount incl. GST back to the amount before GST (invoice lines when prices are quoted before GST).
  def excl(amount, gst) = gst&.added? ? r2(amount.to_d / (1 + (gst.rate / 100))) : r2(amount)

  # The tiers to apply: these, or the default when there are none.
  def tiers_or_default(tiers) = tiers.presence || DEFAULT

  # A tier's window in minutes before pick-up: hours x 60, or since midnight of the trip day.
  def window(tier, pickup_minute) = tier.day? ? pickup_minute : tier.hours * 60

  # "50%, less than 48 hours before", "Full, on the day", "S$50.00 admin fee, less than 24 hours before".
  def tier_text(tier)
    what = if tier.amount? then "#{money(tier.amount)} admin fee"
    elsif tier.pct >= 100 then "Full"
    else "#{tier.pct}%"
    end
    "#{what}, #{tier.day? ? 'on the day' : "less than #{hours_text(tier.hours)} before"}"
  end

  # "Free, 48 hours or more before" (the widest hours tier), "Free, before the day of the trip" (only a day tier).
  def free_text(tiers)
    hours = tiers_or_default(tiers).reject(&:day?).map(&:hours)
    hours.any? ? "Free, #{hours_text(hours.max)} or more before" : "Free, before the day of the trip"
  end

  # The fee for cancelling one trip at `at`: date, time (minutes after midnight), price (incl. GST), confirmed.
  # Not confirmed: free. Else the matching tier with the smallest window (day: the same calendar day from midnight;
  # hours: less than that many hours before pick-up); none = free.
  def fee_for(tiers, date:, time:, price:, confirmed:, at:)
    tiers = tiers_or_default(tiers)
    diff = (date.in_time_zone + time.minutes - at) / 60.0
    hours = [ (diff / 60).floor, 0 ].max
    return Fee.new(fee: 0.to_d, tier: nil, text: "Free, not confirmed yet", free: true, hours:) unless confirmed

    same_day = at.in_time_zone.to_date >= date
    tier = tiers.each_with_index.select { |t, _| t.day? ? same_day : diff < t.hours * 60 }
                .min_by { |t, i| [ window(t, time), i ] }&.first
    return Fee.new(fee: 0.to_d, tier: nil, text: free_text(tiers), free: true, hours:) unless tier

    fee = tier.amount? ? r2(tier.amount) : r2(price.to_d * tier.pct / 100)
    Fee.new(fee:, tier:, text: tier_text(tier), free: fee.zero?, hours:)
  end

  # The sentence customers see: "Free if cancelled 48 hours or more before pick-up; 50% of the trip price if less than
  # 48 hours before; the full price on the day of the trip." (+ " Fees include GST." when GST is on).
  def policy_text(tiers, gst: false)
    tiers = tiers_or_default(tiers)
    by_hours = tiers.reject(&:day?).sort_by { -it.hours }
    what = ->(t) { t.amount? ? "a #{money(t.amount)} admin fee" : t.pct >= 100 ? "the full price" : "#{t.pct}% of the trip price" }
    parts = [ by_hours.any? ? "Free if cancelled #{hours_text(by_hours.first.hours)} or more before pick-up" : "Free if cancelled before the day of the trip" ]
    by_hours.each { parts << "#{what.(it)} if less than #{hours_text(it.hours)} before" }
    tiers.select(&:day?).each { parts << "#{what.(it)} on the day of the trip" }
    "#{parts.join('; ')}.#{' Fees include GST.' if gst}"
  end

  # What can be done with a trip: state cancelled | requested | done | live | nil, its pick-up (date + time), confirmed.
  def can_cancel(date:, time:, confirmed:, state: nil, now: nil)
    return Can.new(ok: false, mode: "no", why: "cancelled") if state == "cancelled"
    return Can.new(ok: false, mode: "no", why: "requested") if state == "requested"
    return Can.new(ok: false, mode: "no", why: "done") if state == "done"
    return Can.new(ok: false, mode: "no", why: "live") if state == "live" || (now && now >= date.in_time_zone + time.minutes)

    Can.new(ok: true, mode: confirmed ? "request" : "now", why: "")
  end

  # fee_type for the customer (emails E14): none (no policy fee), policy, reduced, waived.
  def fee_type(policy_fee, fee)
    return "none" unless policy_fee.to_d.positive?
    return "waived" unless fee.to_d.positive?

    fee.to_d < policy_fee.to_d ? "reduced" : "policy"
  end

  # How the fee is billed. paid: what was prepaid for the cancelled trips (nil = billed after the trip).
  def billing(fee, paid)
    fee = r2(fee)
    return Billing.new(billing: fee.positive? ? "next_invoice" : "none", refund: 0.to_d, due: 0.to_d) if paid.nil?
    return Billing.new(billing: "refund_full", refund: r2(paid), due: 0.to_d) unless fee.positive?

    fee <= paid ? Billing.new(billing: "refund", refund: r2(paid - fee), due: 0.to_d) : Billing.new(billing: "due", refund: 0.to_d, due: r2(fee - paid))
  end

  # "Cancellation fee, 15 Jan 8:30 AM trip, 50%, less than 48 hours before"
  def fee_line(date, time, text) = "Cancellation fee, #{date.day} #{MONTHS[date.month - 1]} #{Company.time_text(time)} trip, #{text}"

  # Split a final total over items ({ fee, price }) in proportion to their policy fees (or prices when every policy fee
  # is 0); the cents left land on the last one.
  def split(total, items)
    total = r2(total)
    base = items.map { [ it[:fee].to_d, 0 ].max }
    weights = base.sum.positive? ? base : items.map { it[:price].to_d.positive? ? it[:price].to_d : 1.to_d }
    sum = weights.sum.positive? ? weights.sum : 1.to_d
    left = total
    items.each_index.map do |i|
      next left if i == items.size - 1

      v = r2(total * weights[i] / sum)
      left = r2(left - v)
      v
    end
  end

  # Accounting Steps (was "What to Enter in Xero"), by hand until Convoy makes the documents (F3): value (the cancelled
  # trips, incl. GST), fee (incl. GST), paid (nil = billed after the trip), gst, who (billed to), lines (fee line texts),
  # invoiced (a cancelled trip was already on an invoice). -> { steps: [..], billing: Billing }
  def accounting_steps(value:, fee:, paid:, gst:, who: nil, lines: [], invoiced: false)
    gst ||= Gst.off
    b = billing(fee, paid)
    fee = r2(fee)
    before = excl(fee, gst)
    tax = r2(fee - before)
    who = who.presence || "the client"
    with_gst = ->(base) { gst.on? ? "#{money(base)} + GST #{money(tax)} (standard-rated)" : money(base) }
    steps = []
    if paid.nil?
      steps << (fee.positive? ? "Add the cancellation fee to #{who}’s next invoice: #{with_gst.(before)}. Line: #{lines.join('; ')}" :
                                "Nothing to bill: the cancelled trips come off the next invoice.")
      steps << "A cancelled trip was already invoiced: raise a credit note for it (#{money(value)})." if invoiced
      return { steps:, billing: b }
    end

    steps << "Credit note to #{who} for the full value of the cancelled trips: #{money(value)}#{' incl. GST' if gst.on?}."
    if fee.positive?
      steps << "Invoice for the cancellation fee: #{with_gst.(before)}#{", total #{money(fee)}" if gst.on?}. Line: #{lines.join('; ')}"
      steps << "Apply the credit note to the fee invoice (#{money([ fee, r2(value) ].min)})."
    end
    if %w[refund refund_full].include?(b.billing)
      steps << (b.refund.positive? ? "Refund what is left of the credit: #{money(b.refund)}." : "Nothing left to refund.")
    end
    steps << "The fee is more than was paid: #{money(b.due)} stays due on the fee invoice." if b.billing == "due"
    { steps:, billing: b }
  end
end
