# Next 12 Months of a School Run: per month the runs, the No School days, the paid share and what the main contractor
# is billed (monthly price x share; or the runs x the run price when charged per trip). A month with no runs is still
# billed at the monthly price. V7-G2: a split School Run gives what each payer is billed (`payers`).
module SchoolRuns
  class BillPreview < ApplicationService
    def initialize(trip, from = Date.current)
      @trip = trip
      @from = [ from, trip.starts_on ].max.beginning_of_month
    end

    def call
      to = (@from + 11.months).end_of_month
      ctx = Calendars::Context.for(@trip.company, from: @from, to:)
      pricers = Hash.new { |h, trip| h[trip] = Pricing::TripPrice.new(trip, ctx) }.compare_by_identity
      split = Trips::PayerSplit.new(@trip, ctx)
      (0..11).map do |i|
        month = @from + i.months
        runs = ctx.trip_dates(@trip, month, month.end_of_month)
        views = views(runs, month)
        pricer = pricers[views.last]
        factor = pricer.month_factor(month)
        row = { month: month.strftime("%Y-%m"), runs: runs.size, no_school_days: ctx.no_school_days(@trip, month, month.end_of_month),
                share: factor.round(4) }
        next row.merge(split_amounts(split, pricers, runs)) if split.split?

        # A month with one price is billed as one; when the price or the trip changes inside it, by its runs (V9-R2).
        amount = if views.uniq { [ it.price, it.price_basis ] }.one? && views.last.charge_per_month? then (views.last.price * factor).round(2)
        else runs.sum { |d| (t = view(d)) && pricers[t].run_price(slot: 1, date: d) * t.vehicles_count }
        end
        row.merge(amount:)
      end
    end

    private

    # The trip as it runs on a date, one object per revision.
    def view(date) = (@views ||= {})[@trip.revision_on(date).id] ||= @trip.on(date)
    def views(runs, month) = runs.map { view(it) }.uniq(&:trip_revision).presence || [ view(month.end_of_month) ]

    # V7-G2 Who Do You Bill? with 2+ payers: what each is billed for the month's runs (a closed school pays nothing on
    # its closed days, Trips::PayerSplit), and the total.
    def split_amounts(split, pricers, runs)
      by = split.payers.to_h { [ it, 0.to_d ] }
      runs.each do |d|
        t = view(d)
        (1..t.vehicles_count).each { |slot| split.call(pricers[t].run_price(slot:, date: d), d).each { by[it.party] += it.amount } }
      end
      payers = by.map { |p, amount| { client_id: p.client_id, name: p.client.name, amount: } }
      { amount: payers.sum { it[:amount] }, payers: }
    end
  end
end
