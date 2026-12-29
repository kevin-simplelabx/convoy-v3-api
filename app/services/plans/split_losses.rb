# What plans split before 2026-12-29 lost (Plans::CarryRoute carries it now): for `rake plans:split_losses`. Reads only. A split
# made a copy of the plan from a date (a version: same school, session and name before "| from …", with a line in school_plan_changes)
# without the route's cover buses, single-run covers and Route Charges from that date, and its runs were made again without what was
# changed by hand on them. Call inside the company's tenant.
#   Loss: school, route, from .. to, kind (cover_bus | run_cover | route_charge | run_change), what, days (cover: school days
#   without it), amount (nil = not known), source id
# A route that has a cover or a charge of its own on these dates is not listed: somebody already put it back.
module Plans
  class SplitLosses < ApplicationService
    Loss = Data.define(:school, :route, :from, :to, :kind, :what, :days, :amount, :source_id)

    def call
      plans = SchoolPlan.where(in_use: true).includes(:school, :plan_changes, routes: [ :charges, { replacements: :vehicle } ]).order(:effective_from).to_a
      plans.group_by { [ it.school_id, it.session, base(it.name) ] }.values.flat_map do |versions|
        versions.each_with_index.flat_map { |old, i| copies(versions.drop(i + 1)).each_with_index.flat_map { |copy, k| losses(old, copy, first: k.zero?) } }
      end
    end

    private

    def base(name) = name.split(/ [|·] from /).first
    # The versions made by a split, up to the first plan that was not.
    def copies(later) = later.take_while { it.plan_changes.any? }

    def losses(old, copy, first:)
      by_number = copy.routes.index_by(&:number)
      old.routes.flat_map do |route|
        to = by_number[route.number] or next []
        list = covers(route, to, copy) + run_covers(route, to, copy)
        first ? list + charge(route, to, copy) + run_changes(route, copy) : list
      end
    end

    def covers(route, to, copy)
      route.replacements.filter_map do |c|
        days = ([ c.starts_on, copy.effective_from ].max..[ c.ends_on, copy.effective_to ].compact.min).select { |d| school_day?(copy.school, d) && to.replacement_on(d).nil? }
        next if days.empty?

        us = c.arranged_by_us? && c.daily_rate
        Loss.new(school: copy.school.name, route: route.label, from: days.first, to: days.last, kind: "cover_bus", days: days.size, source_id: c.id,
                 what: "#{c.vehicle.plate}#{" at S$#{format('%.2f', c.daily_rate)} a day" if us}", amount: us ? (c.daily_rate * days.size).round(2) : nil)
      end
    end

    def run_covers(route, to, copy)
      dates = copy.effective_from..copy.effective_to
      there = Replacement.where(school_route_id: to.id, run_date: dates).pluck(:run_date)
      Replacement.where(school_route_id: route.id, run_date: dates).where.not(run_date: there).includes(:vehicle, :driver, :operator_driver).map do |r|
        Loss.new(school: copy.school.name, route: route.label, from: r.run_date, to: r.run_date, kind: "run_cover", days: 1, source_id: r.id,
                 what: [ r.kind_name, r.vehicle&.plate, r.new_driver_label ].compact_blank.join(", "), amount: nil)
      end
    end

    # Amount: a bill (a month or a term); nil for a % when the bus size has no rate.
    def charge(route, to, copy)
      return [] if to.charges.any?

      (route.charges.select { it.starts_on > copy.effective_from } << RouteCharges.on(route, copy.effective_from)).compact.sort_by(&:starts_on).map do |c|
        rate = RouteCharges.billing(copy.school, copy.effective_from)[:rates][route.bus_type]
        Loss.new(school: copy.school.name, route: route.label, from: [ c.starts_on, copy.effective_from ].max, to: copy.effective_to, kind: "route_charge", days: nil, source_id: c.id,
                 what: "#{c.kind == 'pct' ? "#{c.value.to_f}%" : "S$#{format('%.2f', c.value)}"} a bill, #{c.reason}", amount: c.kind == "amt" ? c.value : rate && c.amount(rate))
      end
    end

    # Runs the split took off the old route although somebody had changed them; the new run knows nothing of it.
    def run_changes(route, copy)
      TripOccurrence.where(school_route_id: route.id, status: "removed", date: copy.effective_from..).where("overridden_fields <> '{}'").order(:date).map do |o|
        Loss.new(school: copy.school.name, route: route.label, from: o.date, to: o.date, kind: "run_change", days: 1, source_id: o.id,
                 what: "changed by hand: #{(o.cancelled_at ? [ 'cancelled' ] : o.overridden_fields - %w[operator_cost]).join(', ')}", amount: nil)
      end
    end

    def school_day?(school, date)
      @years ||= Hash.new { |h, s| h[s] = s.academic_years.includes(:terms, :holidays).to_a }
      year = @years[school].find { (it.starts_on..it.ends_on).cover?(date) }
      year ? year.school_day?(date) : date.on_weekday?
    end
  end
end
