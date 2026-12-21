# Plan's cost and goal rules, ported from the prototype's logic/plan.js (target, stretch, goals, fixStd, energy, perKm, ends). Pure:
# they take a FleetPlan::Config and a bus's own goals (FleetPlanVehicleGoal or nil), nothing is read from the database.
# Money is BigDecimal rounded to cents; km and drive times come from `Roads` (road first, else a flagged straight line).
module FleetPlan
  module Rules
    module_function

    # Size band of a bus (logic/plan.js size): :s up to 15 seats, :m 16–35, :b 36 and up.
    def size(seats)
      n = seats.to_i
      if n > SIZE_BANDS[:m][:max_seats] then :b elsif n > SIZE_BANDS[:s][:max_seats] then :m else :s end
    end

    # Monthly revenue target: the bus's own, else by size (16–35 follows the 36+ target until it has its own).
    def target(config, goal, seats)
      return goal.target if goal&.target

      case size(seats)
      when :s then config.target_small.to_d
      when :m then (config.target_mid || config.target_big).to_d
      else config.target_big.to_d
      end
    end

    # Stretch goal a month: the target plus the bus's own % above it, else the company %. Whole dollars (as the prototype's Math.round).
    def stretch(config, goal, seats)
      pct = goal&.stretch_pct || config.stretch_pct
      (target(config, goal, seats) * (1 + (pct.to_d / 100))).round(0, half: :up)
    end

    # One bar with three marks: break-even (the costs counted), target and stretch. Positions are % of a scale a little past the
    # largest. band: below (under break-even), be (past it, short of target), tgt (target met), str (stretch met).
    def goals(revenue, break_even, target, stretch)
      rev, be, tgt = revenue.to_d, break_even.to_d, target.to_d
      str = [ stretch.to_d, tgt ].max
      max = [ rev, be, tgt, str, 1 ].max * 1.08
      pos = ->(x) { [ (x / max * 1000).round / 10.0, 100 ].min }
      band = if be.positive? && rev < be then "below" elsif tgt.positive? && rev < tgt then "be" elsif str.positive? && rev < str then "tgt" else "str" end
      { band:, fill: pos.(rev), break_even_pos: be.positive? ? pos.(be) : nil, target_pos: tgt.positive? ? pos.(tgt) : nil,
        stretch_pos: str.positive? ? pos.(str) : nil, to_break_even: (be - rev).round(2), to_target: (tgt - rev).round(2),
        to_stretch: (str - rev).round(2), over_break_even: (rev - be).round(2) }
    end

    # Energy type a bus is costed as: hybrid and electric have their own rates, diesel, petrol and anything else cost as diesel.
    def energy(fuel_type) = %w[hybrid electric].include?(fuel_type.to_s) ? fuel_type.to_s : "diesel"

    # The standard energy and maintenance per km for an energy type and size (the backup when a bus has too few records).
    def per_km(config, fuel_type, seats)
      type = energy(fuel_type)
      band = size(seats)
      rates = config.rates.fetch(type)
      rate = rates[band] || rates.fetch(:b) # a Config with no 16–35 figures (older settings) reads the 36+ ones
      { type:, band:, energy: rate[:energy].to_d, maintenance: rate[:maintenance].to_d }
    end

    # Why a line takes the standard: it cannot come from records, Use Records is off, or the bus has too few records yet.
    def standard_reason(can, use_records)
      if !can then "standard_only" elsif !use_records then "records_off" else "not_enough_records" end
    end

    # Fixed costs a month of a bus, for planning only (the instalment counts even on a paid-up bus). Records first (19/12/2026):
    # the bus's own monthly figure wins; else a rented bus's instalment is its rental price (`rental`, records.instalment), whatever
    # the switch (Q21); else each line takes the bus's own records a month (records { line => a month }) when the line can come from
    # records, Use Records is on and the amount is above 0 (Q22); else the band's standard (a year / 12 for yearly lines).
    # Result: { total:, own:, band:, parts: [{ line:, label:, amount:, source: own|rental|records|standard, reason:, band:, window_months: }] },
    # zero lines left out. reason (standard only): standard_only | records_off | not_enough_records; window_months = the records window.
    def fixed_standard(config, goal, seats, records: {}, rental: false)
      band = size(seats)
      if goal&.fixed_monthly
        amount = goal.fixed_monthly.round(2)
        return { total: amount, own: true, band:, parts: [ { line: "bus", label: "This bus", amount:, source: "own", reason: nil, band:, window_months: nil } ] }
      end

      column = fixed_band(config, band)
      parts = LINES.filter_map do |line, meta|
        row = config.fixed.fetch(line)
        recorded = records[line].to_d
        source = if rental && line == "instalment" && recorded.positive? then "rental"
        elsif meta[:records] && row[:use_records] && recorded.positive? then "records"
        else "standard"
        end
        amount = source == "standard" ? row[column].to_d / meta[:months] : recorded
        next unless amount.positive?

        { line:, label: source == "rental" ? "Rental" : meta[:label], amount:, source:,
          reason: source == "standard" ? standard_reason(meta[:records], row[:use_records]) : nil, band:,
          window_months: source == "rental" ? nil : meta[:window] }
      end
      { total: parts.sum(0.to_d) { it[:amount] }.round(2), own: false, band:, parts: parts.map { it.merge(amount: it[:amount].round(2)) } }
    end

    # The band whose standard figures a bus takes: its own, except 16–35 reads 36+ while no 16–35 figure is set at all (logic/plan.js
    # fixBand; the data step copied them, so only a Config built without them).
    def fixed_band(config, band) = band == :m && config.fixed.values.all? { it[:m].nil? } ? :b : band

    # The standard fixed costs a month of each band, records left aside (the line under the fixed costs in Goals and Costs).
    def standard_total_month(config)
      SIZES.to_h do |band|
        [ band, LINES.sum(0.to_d) { |line, meta| config.fixed.fetch(line)[fixed_band(config, band)].to_d / meta[:months] }.round(2) ]
      end
    end

    # A bus's share of the shared fixed costs (V5-C1): each cost a month ÷ the own buses running trips that day (`split_over`), a line
    # rounded to cents, the bus's amount = the lines added. Only costs with an amount count; no bus to split over = no lines.
    def shared_lines(config, split_over)
      return [] unless split_over.to_i.positive?

      config.shared.map { { id: it[:id], name: it[:name], total: it[:amount].to_d, split_over:, amount: (it[:amount].to_d / split_over).round(2) } }
    end

    # ---- Board rules (V4-F2: logic/plan.js leg, tripKm, gap, day, fit). An item is { key:, start:, end: (minutes of the day),
    # from:, to: ([lat, lng] of its first pick-up / last drop-off, nil = not on the map), pax: }. `roads` answers legs like Roads
    # (FleetPlan::RoadBook on the board); a leg it cannot answer is the straight line at 30 km/h, flagged.

    GAP_TIGHT = 10       # minutes to spare under which a gap is tight
    GAP_UNKNOWN_TIGHT = 15 # with a place not on the map: judged on the gap alone
    START_MINUTES = 5    # added to every drive to get going
    FIT_ORDER = %w[good unk tight cant small clash].freeze

    # One drive: { km:, min:, straight_line: }, nil when a place is not on the map.
    def leg(roads, a, b)
      return if a.nil? || b.nil?
      return { km: 0.0, min: 0.0, straight_line: false } if a == b

      roads.legs([ [ a, b ] ]).first || begin
        km = Roads.straight_km(a, b)
        { km:, min: km / Roads::STRAIGHT_KMH * 60, straight_line: true }
      end
    end

    def drive_minutes(leg) = leg && (leg[:min] + START_MINUTES).round

    # Length of a trip from its stops in order: { km:, straight_line_legs: }; nil with fewer than two stops on the map.
    def trip_km(points, roads: Roads)
      list = points.compact
      return if list.size < 2

      legs = list.each_cons(2).map { |a, b| leg(roads, a, b) }
      { km: legs.sum { it[:km] }, straight_line_legs: legs.count { it[:straight_line] } }
    end

    # The gap between two trips on one bus (a ends, b starts): { gap:, km:, drive_minutes:, spare:, straight_line:, verdict: }.
    # verdict: clash (they overlap), cant (no time to drive across), tight (under 10 minutes to spare), good, unk (a place is
    # not on the map: tight under 15 minutes, else unk).
    def gap(a, b, roads: Roads)
      free = b[:start] - a[:end]
      road = leg(roads, a[:to], b[:from])
      dm = drive_minutes(road)
      sl = !!road&.dig(:straight_line)
      return { gap: free, km: road&.dig(:km), drive_minutes: dm, spare: nil, straight_line: sl, verdict: "clash" } if free.negative?
      return { gap: free, km: nil, drive_minutes: nil, spare: nil, straight_line: false, verdict: free < GAP_UNKNOWN_TIGHT ? "tight" : "unk" } if dm.nil?

      spare = free - dm
      verdict = if spare.negative? then "cant" elsif spare < GAP_TIGHT then "tight" else "good" end
      { gap: free, km: road[:km], drive_minutes: dm, spare:, straight_line: sl, verdict: }
    end

    # One bus's day: items in time order with the gap before each, the clashes (pairs of keys that overlap), empty km between
    # trips, gaps with a place not on the map (unknown) and gaps measured as a straight line.
    def day(items, roads: Roads)
      list = items.sort_by { [ it[:start], it[:end] ] }
      out = []
      clashes = []
      list.each_with_index do |x, i|
        out << { item: x, gap: i.zero? ? nil : gap(list[i - 1], x, roads:) }
        list.first(i).each { |y| clashes << [ y[:key], x[:key] ] if y[:end] > x[:start] }
      end
      gaps = out.filter_map { it[:gap] }
      { list: out, clashes:, empty_km: gaps.sum { it[:km] || 0 },
        unknown: gaps.count { it[:km].nil? && it[:verdict] != "clash" }, straight_line_legs: gaps.count { it[:straight_line] } }
    end

    # How well an item fits each bus, best first (Best Bus for This Trip; the FE runs the same rule while dragging, shared cases
    # in .api-documents/convoy-os/plan-fit-cases.json). by_vehicle { vehicle_id => [items] } (the item itself is left out),
    # buses [{ id:, seats: }]. Each: { vehicle_id:, verdict: good|unk|tight|cant|small|clash, clash:, before:, after:, prev:, next:, extra_km:, spare: }.
    def fit(item, by_vehicle, buses, roads: Roads)
      buses.map { fit_bus(item, by_vehicle[it[:id]] || [], it, roads) }
           .sort_by.with_index { |f, i| [ FIT_ORDER.index(f[:verdict]), -f[:spare], f[:extra_km] || 0, i ] }
    end

    def fit_bus(item, items, bus, roads)
      list = items.reject { it[:key] == item[:key] }.sort_by { it[:start] }
      clash = list.find { it[:start] < item[:end] && it[:end] > item[:start] }
      return { vehicle_id: bus[:id], verdict: "clash", clash:, before: nil, after: nil, prev: nil, next: nil, extra_km: nil, spare: -999 } if clash

      prev = list.select { it[:end] <= item[:start] }.last
      nxt = list.find { it[:start] >= item[:end] }
      before = prev && gap(prev, item, roads:)
      after = nxt && gap(item, nxt, roads:)
      verdicts = [ before, after ].compact.map { it[:verdict] }
      worst = %w[cant tight unk].find { verdicts.include?(it) } || "good"
      small = item[:pax].to_i.positive? && bus[:seats].to_i.positive? && item[:pax].to_i > bus[:seats].to_i
      spares = [ before, after ].compact.filter_map { it[:spare] }
      saved = prev && nxt ? leg(roads, prev[:to], nxt[:from])&.dig(:km) || 0 : 0
      extra = prev || nxt ? [ (before&.dig(:km) || 0) + (after&.dig(:km) || 0) - saved, 0 ].max : nil
      { vehicle_id: bus[:id], verdict: small ? "small" : worst, clash: nil, before:, after:, prev:, next: nxt, extra_km: extra,
        spare: spares.min || 999 }
    end

    # A bus's first and last legs of the day: from where it is parked (home: [lat, lng]) to the first pick-up, and from the last
    # drop-off back. items: [{ start:, end: (minutes of the day), from: [lat, lng], to: [lat, lng] }]. Each leg = its road time + 5
    # minutes to get going. Returns { out: { km:, minutes:, leave:, straight_line: }, back: { ..., home: }, km:, unknown:, straight_line_legs: },
    # or nil with no parking pin or no trip. A leg with a place not on the map has km nil and counts in `unknown`.
    def ends(home, items, roads: Roads)
      list = items.select { it[:start] }.sort_by { it[:start] }
      return if home.nil? || list.empty?

      first, last = list.first, list.last
      out, back = roads.legs([ [ home, first[:from] ], [ last[:to], home ] ])
      out_min, back_min = [ out, back ].map { it && (it[:min] + 5).round }
      { out: { km: out&.dig(:km), minutes: out_min, leave: out_min && first[:start] - out_min, straight_line: !!out&.dig(:straight_line) },
        back: { km: back&.dig(:km), minutes: back_min, home: back_min && last[:end] + back_min, straight_line: !!back&.dig(:straight_line) },
        km: (out&.dig(:km) || 0) + (back&.dig(:km) || 0), unknown: [ out, back ].count(&:nil?),
        straight_line_legs: [ out, back ].count { it&.dig(:straight_line) } }
    end
  end
end
