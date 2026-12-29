# Which bus fits, and what changes for everyone else (V9-R4, port of logic/move-check.js; pure, no database). For one
# session and one operation: join (a child new to the session), move (a new address), leave (the child comes off).
#
#   RouteFit::MoveCheck.call(session: "AM" | "PM", op:, rid:, home: { ll:, postal: }, stop_name:, school: [lat, lng], p:,
#                            routes:, at: { route_id => place }, road:)
#   p: { arr_from:, arr_to: (minutes), hard_cap: (minutes), base_dwell:, per_student: (seconds) }
#   routes: [{ id:, label:, free: (seats left today), start:, end: (minutes), stops: [{ id:, name:, ll:, tm:, riders: [], postals: [] }] }]
#
# → { current: the child's stop now or nil, list: [one result per route, the best first], best: route id or nil, straight_line_legs: }
# A result: { id, label, current, ok, why: [{ code: full | long, … }], free (seats left after the change), joins_stop, stop,
#   place (0 = first), places, tm, end, end_was, start, start_was, span, net (minutes the bus drives more or less), cost,
#   rows: [{ id, name, was, now, change, riders, tag: nil | new | join | gone | left, ll }], riders_changed, largest_change }
#
# The best bus is the one that costs least: extra minutes driven + 1 for every 10 student-minutes changed. The child's own
# bus stays when another is not better by more than KEEP. The bus reaches school at the same time as before (AM), unless
# arriving later inside the window changes fewer children; PM leaves school at the same time. A stop left with nobody goes;
# changes under 0.75 minute are left out; a child at the same block (6-digit postal code) as a stop joins it. A trip already
# over the longest ride may not get longer. `leave` keeps every time as it is.
module RouteFit
  class MoveCheck
    KEEP = 3
    STILL = 0.75

    def self.call(**) = new(**).call

    def initialize(session:, op:, rid:, home:, school:, p:, routes:, stop_name: nil, at: {}, road: nil)
      @am = session != "PM"
      @op = op
      @rid = rid
      @home = home&.dig(:ll)
      @postal = home&.dig(:postal).to_s.gsub(/\D/, "").then { it if it.length == 6 }
      @school = school
      @p = p || {}
      @routes = routes
      @stop_name = stop_name
      @at = at || {}
      @road = road
      @st = { legs: Set.new }
    end

    def call
      none = { current: nil, list: [], best: nil, straight_line_legs: 0 }
      return none if @routes.empty? || (@op != "leave" && @home.nil?)

      cur = current
      if @op == "leave"
        r = cur && @routes.find { it[:id] == cur[:route] }
        return r ? { current: cur, list: [ off(r) ], best: r[:id], straight_line_legs: 0 } : none
      end

      list = @routes.select { it[:stops].any? }.map { one(it) }.sort_by do |x|
        [ x[:ok] ? 0 : 1, x[:why].size, x[:cost] - (x[:current] ? KEEP : 0), x[:current] ? 0 : 1, x[:net] ]
      end
      { current: cur, list:, best: list.find { it[:ok] }&.dig(:id), straight_line_legs: @st[:legs].size }
    end

    private

    def rides?(stop) = stop[:riders].include?(@rid)
    def others(stop) = stop[:riders].count { it != @rid }
    def round(v) = (v + 0.5).floor
    def tenth(v) = round(v * 10) / 10.0

    def current
      @routes.flat_map { |r| r[:stops].select { rides?(it) }.map { [ r, it ] } }.last&.then do |r, s|
        { route: r[:id], label: r[:label], stop_id: s[:id], name: s[:name], tm: round(s[:tm]), alone: s[:riders].one?, ll: s[:ll] }
      end
    end

    # Minutes from each stop to school (AM, negative) or from school to each stop (PM), at the route's own pace.
    def model(stops, tt, dw)
      t = 0
      if @am
        points = stops.pluck(:ll) << @school
        (stops.size - 1).downto(0).map { |i| t -= dw + tt.(points[i], points[i + 1]) }.reverse
      else
        points = [ @school, *stops.pluck(:ll) ]
        stops.each_index.map { |i| t += (i.positive? ? dw : 0) + tt.(points[i], points[i + 1]) }
      end
    end

    # One route with the child on it.
    def one(r)
      all = r[:stops]
      base = all.select { others(it).positive? }
      dw = RouteFit.dwell(@p)
      tt = RouteFit.timer(r, { school: @school, road: @road }, @am, dw, @st)
      was = model(all, tt, dw)
      c = { r:, all:, base:, dw:, tt:, old: all.each_with_index.to_h { |s, i| [ s[:id], { tm: s[:tm], m: was[i] } ] },
            driven: was.empty? ? 0 : (@am ? was.first : was.last).abs, span: @am ? r[:end] - all.first[:tm] : all.last[:tm] - r[:start],
            join: @postal && base.index { Array(it[:postals]).include?(@postal) } }
      b = pick_place(c)
      own = all.find { rides?(it) }
      rows = rows_of(b, c, own, all)
      free = r[:free] + (own ? 1 : 0) - 1
      why = [ ({ code: "full" } if free.negative?), b[:long] ].compact
      changed = rows.sum { |z| z[:change].abs * (z[:tag] == "join" ? z[:riders] - 1 : z[:riders]) }
      { id: r[:id], label: r[:label], current: own.present?, ok: why.empty?, why:, free:, joins_stop: c[:join].present?, stop: c[:join] && base[c[:join]][:name],
        place: b[:place], places: base.size, tm: round(b[:times][c[:join] || b[:place]]), end: round(b[:end]), end_was: round(@am ? r[:end] : all.last[:tm]),
        start: round(b[:start]), start_was: round(@am ? all.first[:tm] : r[:start]), span: round(b[:span]), net: b[:net],
        cost: tenth([ 0, b[:net] ].max + (changed / 10.0)), rows:, riders_changed: b[:kids], largest_change: rows.map { it[:change].abs }.max }
    end

    # The same block's stop, else the place asked for, else the place that adds the fewest minutes.
    def pick_place(c)
      return place(nil, c) if c[:join]

      n = c[:base].size
      return place(@at[c[:r][:id]].clamp(0, n), c) if @at[c[:r][:id]]

      (0..n).map { place(it, c) }.reduce do |b, q|
        better = if b[:long].nil? == q[:long].nil?
          q[:net] < b[:net] - 0.05 || ((b[:net] - q[:net]).abs <= 0.05 && q[:kids] < b[:kids])
        else
          q[:long].nil?
        end
        better ? q : b
      end
    end

    def place(j, c)
      stops = c[:base].dup
      stops.insert(j, { ll: @home, new: true }) if j
      m = model(stops, c[:tt], c[:dw])
      driven = (@am ? m.first : m.last).abs
      at_was = stops.each_with_index.map { |s, i| s[:new] ? nil : c[:old][s[:id]][:tm] + (m[i] - c[:old][s[:id]][:m]) }
      best = timed(stops, at_was, 0, c)
      if @am && j && (shift = later_arrival(stops, at_was, c)) && (q = timed(stops, at_was, shift, c)) && q[:kids] < best[:kids]
        best = q
      end
      t = best[:times]
      finish = @am ? best[:end] : t.last
      start = @am ? t.first : c[:r][:start]
      span = finish - start
      cap = @p[:hard_cap].to_f
      long = { code: "long", max: cap.round, by: round(span - cap), minutes: round(span) } if cap.positive? && span > [ cap, c[:span] ].max + 0.5
      { place: j, stops:, times: t, kids: best[:kids], end: finish, start:, span:, net: tenth(driven - c[:driven]), long: }
    end

    # AM: the shift that leaves the first pick-up where it was, when the arrival stays inside the window.
    def later_arrival(stops, times, c)
      f = stops.index { !it[:new] } or return
      shift = c[:old][stops[f][:id]][:tm] - times[f]
      return if shift.abs < STILL

      arrive = c[:r][:end] + shift
      return if @p[:arr_to] ? arrive > @p[:arr_to] + 0.5 : shift.positive?
      return if @p[:arr_from] && arrive < [ @p[:arr_from], c[:r][:end] ].min - 0.5

      shift
    end

    def timed(stops, times, shift, c)
      t = stops.each_with_index.map do |s, i|
        next if s[:new]

        now = times[i] + shift
        old = c[:old][s[:id]][:tm]
        (now - old).abs < STILL ? old : now
      end
      kids = stops.each_with_index.sum { |s, i| s[:new] || round(t[i]) == round(c[:old][s[:id]][:tm]) ? 0 : others(s) }
      finish = @am ? c[:r][:end] + shift : nil
      (k = stops.index { it[:new] }) && t[k] = between(stops, t, k, finish, c)
      { times: t, kids:, end: finish }
    end

    # The new stop's time, between the stops around it in proportion to the drive to each.
    def between(stops, t, k, finish, c)
      last = k == stops.size - 1
      a = k.positive? ? t[k - 1] : (@am ? nil : c[:r][:start])
      b = last ? finish : t[k + 1]
      da = k.positive? || !@am ? c[:tt].(k.positive? ? stops[k - 1][:ll] : @school, @home) + (k.positive? ? c[:dw] : 0) : 0
      db = !last || @am ? c[:tt].(@home, last ? @school : stops[k + 1][:ll]) + c[:dw] : 0
      return b - db if a.nil?
      return a + da if b.nil?

      a + ((b - a) * ((da + db).positive? ? da / (da + db).to_f : 0.5))
    end

    def rows_of(b, c, own, all)
      rows = b[:stops].each_with_index.map do |s, i|
        now = round(b[:times][i])
        next { id: nil, name: @stop_name, was: nil, now:, change: 0, riders: 1, tag: "new", ll: @home } if s[:new]

        was = round(c[:old][s[:id]][:tm])
        join = i == c[:join]
        { id: s[:id], name: s[:name], was:, now:, change: now - was, riders: others(s) + (join ? 1 : 0), tag: ("join" if join), ll: s[:ll] }
      end
      return rows unless own && others(own).zero?

      before = all.take_while { it != own }.reverse.filter_map { |s| rows.index { |z| z[:id] == s[:id] } }.first
      rows.insert(before ? before + 1 : 0, { id: own[:id], name: own[:name], was: round(own[:tm]), now: nil, change: 0, riders: 0, tag: "gone", ll: own[:ll] })
    end

    # The child comes off: the same stops and times, one child less; a stop with nobody left goes.
    def off(r)
      rows = r[:stops].map do |s|
        n = others(s)
        me = rides?(s)
        t = round(s[:tm])
        { id: s[:id], name: s[:name], was: t, now: me && n.zero? ? nil : t, change: 0, riders: n, tag: (n.zero? ? "gone" : "left" if me), ll: s[:ll] }
      end
      first, last = r[:stops].values_at(0, -1).map { round(it[:tm]) }
      finish = @am ? round(r[:end]) : last
      start = @am ? first : round(r[:start])
      { id: r[:id], label: r[:label], current: true, ok: true, why: [], free: r[:free] + 1, joins_stop: false, stop: nil, place: nil, places: r[:stops].size, tm: nil,
        end: finish, end_was: finish, start:, start_was: start, span: finish - start, net: 0.0, cost: 0.0, rows:, riders_changed: 0, largest_change: 0 }
    end
  end
end
