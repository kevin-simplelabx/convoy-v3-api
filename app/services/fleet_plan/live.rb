# Plan's Live on a date (V4-F2): the fixed items (recurring Scheduler trips per run and vehicle slot, School Bus routes) on
# their pattern bus, layers 1–2 only (trip + From This Date On assignments; route + its vehicle changes), worked out in memory
# by the occurrence generators, so any date works (past the 120-day horizon too). One-day moves and replacements (layers 3–4)
# are not Live: within the horizon the stored run's bus shows as `today_vehicle_id` ("Today only: on PD4472H").
# With money: each item's month (the shown date's month): revenue, runs, run days and operator pay.
#   FleetPlan::Live.call(date:, one_off: false, money: true) → [Item]
# Keys: "trip:<trip_id>:run:<trip_run_id|0>:slot:<n>" and "route:<school_route_id>" (they follow a trip, not a date).
module FleetPlan
  class Live < ApplicationService
    TRIP_INCLUDES = [ *Occurrences::Sync::TRIP_INCLUDES, Trip.shape(:stops), :client, { parties: :client }, :company ].freeze # company: end dates by run count
    SCHOOL_INCLUDES = [ :operator_pay, :bus_size_rates, :attendant_policy ].freeze # SchoolPay::Cost reads all three off route.plan.school
    ROUTE_INCLUDES = [ :vehicle_changes, { plan: { school: SCHOOL_INCLUDES } }, :stops, :attendant ].freeze # no replacements: not Live

    # row: the generator's row on the date. today_only: the stored run is on another bus that day (today_vehicle_id, nil = none).
    # month: { revenue:, runs:, run_days:, operator_pay: (nil = not set) } or nil (one-off, or money off).
    # In a draft (DraftState#place!): vehicle_id = the draft's bus, live_vehicle_id = Live's, moved = they differ.
    # unconfirmed: a FleetPlanUnconfirmedTrip (source "unconfirmed", V5-C2, FleetPlan::Unconfirmed; no trip, route or stops).
    Item = Struct.new(:key, :source, :one_off, :trip, :run, :route, :row, :vehicle_id, :today_only, :today_vehicle_id, :month,
                      :live_vehicle_id, :moved, :unconfirmed, keyword_init: true) do
      def school_route? = source == "route"
      def unconfirmed? = source == "unconfirmed"
      def slot_no = row.slot_no
      def start = row.start_time
      def finish = row.end_time

      # Stops in travel order as [lat, lng] (nil = not on the map). A route ends at the school in the morning and starts there
      # in the afternoon (as Occurrences::Stops gives the Driver app).
      def points = stops.map { it.lat && it.lng ? [ it.lat.to_f, it.lng.to_f ] : nil }

      def stop_names = unconfirmed ? [ unconfirmed.from_text, unconfirmed.to_text ] : stops.map(&:name)

      def title = unconfirmed ? unconfirmed.display_title : route ? route.title : trip.title
      def kind = unconfirmed ? "unconfirmed" : trip ? trip.kind : "school_bus"
      def kind_name = unconfirmed ? "Unconfirmed" : trip ? trip.kind_name : "School Bus"
      def seats_needed = route ? route.riders_count : row.pax

      def stops
        @stops ||= if unconfirmed then []
        elsif route.nil? then trip.stops_in(run&.direction || 1)
        elsif route.plan.session == "am" then [ *route.stops.sort_by(&:position), route.plan.school ]
        else [ route.plan.school, *route.stops.sort_by(&:position) ]
        end
      end
    end

    def self.key_for(trip_id: nil, run_id: nil, slot: 1, route_id: nil) = route_id ? "route:#{route_id}" : "trip:#{trip_id}:run:#{run_id || 0}:slot:#{slot}"

    # "trip:12:run:0:slot:2" → { trip_id: 12, run_id: nil, slot: 2 }; "route:5" → { route_id: 5 }; nil for anything else.
    def self.parse_key(key)
      case key.to_s
      when /\Atrip:(\d+):run:(\d+):slot:(\d+)\z/ then { trip_id: $1.to_i, run_id: $2.to_i.nonzero?, slot: $3.to_i }
      when /\Aroute:(\d+)\z/ then { route_id: $1.to_i }
      end
    end

    def initialize(date:, one_off: false, money: true)
      @date = date
      @month = date.beginning_of_month
      @one_off = one_off
      @money = money
    end

    def call
      @ctx = Calendars::Context.for(ActsAsTenant.current_tenant, from: @month, to: @month.end_of_month)
      fleet = Occurrences::Fleet.new
      @trips = Occurrences::Generator.new(context: @ctx, fleet:, pattern: true)
      @routes = Occurrences::RouteGenerator.new(context: @ctx, fleet:, pattern: true)
      items = fixed_trips + routes + one_offs
      mark_today(items)
      route_revenue(items) if @money
      items
    end

    private

    def fixed_trips
      Trip.kept.recurring.where.not(kind: "dry_run").active_between(@date, @date).includes(*TRIP_INCLUDES).flat_map do |trip|
        rows = @trips.rows(trip, @date, @date).reject(&:skip_reason)
        month = @money && rows.any? ? trip_month(trip) : {}
        trip = trip.on(@date)
        rows.map do |row|
          Item.new(key: self.class.key_for(trip_id: trip.id, run_id: row.trip_run_id, slot: row.slot_no), source: "trip", one_off: false, trip:,
                   run: trip.runs.find { it.line_id == row.trip_run_id }, row:, vehicle_id: row.vehicle_id, month: month[[ row.trip_run_id, row.slot_no ]])
        end
      end
    end

    def one_offs
      return [] unless @one_off

      Trip.kept.one_off.where(starts_on: @date).includes(*TRIP_INCLUDES).flat_map do |trip|
        trip = trip.on(@date)
        @trips.rows(trip, @date, @date).map do |row|
          Item.new(key: self.class.key_for(trip_id: trip.id, run_id: row.trip_run_id, slot: row.slot_no), source: "trip", one_off: true, trip:,
                   run: trip.runs.find { it.line_id == row.trip_run_id }, row:, vehicle_id: row.vehicle_id)
        end
      end
    end

    def routes
      from, to = @money ? [ @month, @month.end_of_month ] : [ @date, @date ]
      SchoolRoute.joins(:plan).merge(SchoolPlan.running_between(@date, @date)).includes(*ROUTE_INCLUDES).filter_map do |route|
        rows = @routes.rows(route, from, to)
        row = rows.find { it.date == @date } or next

        month = @money ? { revenue: 0.to_d, runs: rows.size, run_days: rows.size, operator_pay: nil } : nil
        Item.new(key: self.class.key_for(route_id: route.id), source: "route", one_off: false, route:, row:, vehicle_id: row.vehicle_id, month:)
      end
    end

    # A trip's month per run and slot: { [trip_run_id, slot_no] => { revenue:, runs:, run_days:, operator_pay: } }.
    # Within a month a run's price and cost change only where an assignment or a revision of the trip (V9-R2) starts (prices
    # are per month), so the generator gives one date of each stretch between those starts and the rest is counted (a month is ~2,000 shuttle runs).
    # Revenue: the runs at their price; a trip priced per month counts its month figure once (not a School Run with paid months,
    # whose month can be partly paid). Operator pay: each run's cost (agreed pay spread per run, else the per-run budget), a
    # monthly agreed pay once; nil when nothing is set.
    def trip_month(trip)
      dates = @ctx.trip_dates(trip, @month, @month.end_of_month)
      starts = trip.assignments.map(&:effective_from)
      stats = Hash.new { |h, k| h[k] = { revenue: 0.to_d, runs: 0, costs: [], monthly: [] } }
      dates.slice_when { |a, b| starts.any? { a < it && it <= b } || trip.revision_on(a) != trip.revision_on(b) }.each do |stretch|
        @trips.rows(trip, stretch.first, stretch.first).each do |row|
          s = stats[[ row.trip_run_id, row.slot_no ]]
          s[:revenue] += row.price.to_d * stretch.size
          s[:runs] += stretch.size
          a = assignment(trip, row)
          if a&.pay_amount && a.pay_basis == "month" then s[:monthly] |= [ a ]
          elsif row.operator_cost then s[:costs] << (row.operator_cost.to_d * stretch.size)
          end
        end
      end
      trip = trip.on(@date)
      monthly_price = trip.charge_per_month? && !(trip.school_run? && !trip.paid_months_all?)
      pricer = Pricing::TripPrice.new(trip, @ctx)
      stats.to_h do |(run_id, slot), s|
        revenue = monthly_price ? pricer.month_amount(slot:, run: trip.runs.find { it.line_id == run_id }) : s[:revenue]
        pay = s[:costs].empty? && s[:monthly].empty? ? nil : s[:costs].sum(0.to_d) + s[:monthly].sum(0.to_d) { it.pay_amount.to_d / [ it.slots.size, 1 ].max }
        [ [ run_id, slot ], { revenue: revenue.round(2), runs: s[:runs], run_days: s[:runs], operator_pay: pay&.round(2) } ]
      end
    end

    def assignment(trip, row) = row.trip_assignment_id && trip.assignments.find { it.id == row.trip_assignment_id }

    # School Bus routes at what an operator would be paid for them that month (SchoolPay::Cost, as Vehicle P&L); on an operator
    # bus that is also the operator's pay.
    def route_revenue(items)
      by_school = items.select(&:school_route?).group_by { it.route.plan.school }
      by_school.each do |school, list|
        pay = SchoolPay::Cost.call(school, @month)[:rows].group_by { it.route.id }.transform_values { |rs| rs.sum(0.to_d, &:amount) }
        list.each do |item|
          amount = pay[item.route.id] || 0.to_d
          item.month[:revenue] = amount
          item.month[:operator_pay] = amount if item.row.operator_id
        end
      end
    end

    # Within the horizon, the stored run of the date: a one-off sits on its actual bus; a fixed item whose run is on another bus
    # (a one-day move or a replacement) gets today_vehicle_id (nil = unassigned that day).
    def mark_today(items)
      return if @date > Occurrences::Sync.horizon || items.empty?

      stored = TripOccurrence.where(date: @date, part: 1).where.not(status: %w[cancelled removed skipped])
                             .pluck(:trip_id, :school_route_id, :trip_run_id, :slot_no, :vehicle_id)
                             .to_h { |t, r, run, slot, v| [ [ t, r, run, slot ], v ] }
      items.each do |item|
        id = [ item.trip&.id, item.route&.id, item.row.trip_run_id, item.slot_no ]
        next unless stored.key?(id)

        if item.one_off then item.vehicle_id = stored[id]
        elsif stored[id] != item.vehicle_id
          item.today_only = true
          item.today_vehicle_id = stored[id]
        end
      end
    end
  end
end
