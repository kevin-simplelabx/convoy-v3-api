# Best Bus for This Trip (V4-F2): every bus on the board ranked for one card by Rules.fit (Good fit, Fits by time, Tight,
# Can't make it, Bus too small, Busy), with the gaps before and after on that bus and the extra empty km. The board's columns,
# cards and roads, without the money. In a draft (draft:), the buses as the draft has them. An unconfirmed trip ("p|<id>") can be
# ranked too (V5-C2; its gaps are unknown: no pins).
#   FleetPlan::BestBus.call(date:, key:, show_sb_operator: false) → Hash, or raises ActiveRecord::RecordNotFound for a key not on the date
module FleetPlan
  class BestBus < Board
    LABELS = { "good" => "Good fit", "unk" => "Fits by time", "tight" => "Tight", "cant" => "Can't make it", "small" => "Bus too small", "clash" => "Busy" }.freeze
    BEST = %w[good unk tight].freeze

    def initialize(date:, key:, show_sb_operator: false, draft: nil, today: Date.current)
      super(date:, show_sb_operator:, draft:, today:)
      @key = key
    end

    def call
      @items = Live.call(date: @date, money: false)
      place_draft!
      @items += Unconfirmed.items(@date)
      item = @items.find { it.key == @key && !it.one_off } or raise ActiveRecord::RecordNotFound
      columns!
      @homes = {}
      @roads = road_book
      buses = @columns.compact
      by_vehicle = @by_vehicle.except(nil).transform_values { |l| l.reject(&:one_off).map { rule_item(it) } }
      ranked = Rules.fit(rule_item(item), by_vehicle, buses.map { { id: it.id, seats: it.seats } }, roads: @roads)
      best = ranked.find { it[:vehicle_id] != item.vehicle_id && BEST.include?(it[:verdict]) }
      { key: item.key, date: @date, title: item.title, start: item.start, end: item.finish,
        start_hm: hm(item.start), end_hm: hm(item.finish), vehicle_id: item.vehicle_id, seats_needed: seats_needed(item),
        buses: ranked.map { row(it, item, it.equal?(best)) } }
    end

    private

    def row(fit, item, best)
      v = @vehicles[fit[:vehicle_id]]
      { vehicle_id: v.id, plate: v.plate, seats: v.seats, ownership: v.own? ? "own" : "operator", verdict: fit[:verdict], label: LABELS[fit[:verdict]],
        current: v.id == item.vehicle_id, best:, clash: fit[:clash] && neighbour(fit[:clash]),
        before: fit[:before] && fit[:before].merge(neighbour(fit[:prev])).merge(km: fit[:before][:km]&.round(2)),
        after: fit[:after] && fit[:after].merge(neighbour(fit[:next])).merge(km: fit[:after][:km]&.round(2)),
        extra_km: fit[:extra_km]&.round(2), spare: fit[:spare].abs == 999 ? nil : fit[:spare] }
    end

    def neighbour(rule_item)
      other = @items.find { it.key == rule_item[:key] }
      { key: other.key, title: other.title, start_hm: hm(other.start), end_hm: hm(other.finish) }
    end
  end
end
