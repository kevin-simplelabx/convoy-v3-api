# One Live Ops view today (V5-D1): filters (offered from the client's runs today before filtering; a group with one value
# is not shown), then on the filtered runs the KPIs, Needs Attention, tab counts, the rows of the tab and the map (route
# lines + buses). Filters are not saved with the view.
module LiveViews
  class Board < ApplicationService
    TABS = {
      "all" => ->(_r) { true }, "attention" => ->(r) { r.attention.any? }, "running" => ->(r) { r.status.in?(%w[running on_the_way]) },
      "not_started" => ->(r) { r.status.in?(%w[scheduled not_started]) }, "ended" => ->(r) { r.status.in?(%w[ended missed cancelled]) }
    }.freeze
    FILTERS = %i[kinds routes vehicle_ids site_ids].freeze

    def initialize(view:, filters: {}, tab: nil, now: Time.current)
      @view = view
      @client = view.client
      @filters = FILTERS.index_with { |k| Array(filters[k]).compact_blank.map(&:to_s) }
      @tab = TABS.key?(tab) ? tab : "all"
      @now = now
    end

    def call
      all = LiveViews.runs(@client, now: @now)
      runs = all.select { pass?(it) }
      { client: client_info, date: @now.to_date, filters: filter_groups(all), filters_on: @filters.values.sum(&:size),
        filters_available: filter_groups(all).values.any? { it[:shown] }, trips_today_unfiltered: all.count { it.status != "cancelled" },
        kpis: kpis(runs), attention: route_changes.map { change_item(it) } + runs.select { it.attention.any? }.map { attention_item(it) },
        tab: @tab, counts: TABS.transform_values { |f| runs.count(&f) }, rows: runs.select(&TABS[@tab]).map(&:row), map: map(runs) }
    end

    private

    def client_info = { id: @client.id, name: @client.name, school: LiveViews.school_ids(@client).any?, archived: @client.discarded? }

    def pass?(run)
      f = @filters
      (f[:kinds].empty? || f[:kinds].include?(run.occ.kind)) && (f[:routes].empty? || f[:routes].include?(run.route)) &&
        (f[:vehicle_ids].empty? || f[:vehicle_ids].include?(run.vehicle_value)) &&
        (f[:site_ids].empty? || f[:site_ids].include?(run.site&.id.to_s))
    end

    # { kinds:, routes:, vehicle_ids:, site_ids: } each { shown, options [{ value, label, on }] } from today's unfiltered runs.
    # Vehicle "none" = no vehicle. Site only when the client has sites (runs with no site give no option).
    def filter_groups(all)
      @filter_groups ||= {
        kinds: group(:kinds, all.map { [ it.occ.kind, it.kind_name ] }),
        routes: group(:routes, all.map { [ it.route, it.route ] }),
        vehicle_ids: group(:vehicle_ids, all.map { [ it.vehicle_value, it.occ.vehicle&.plate || "No vehicle" ] }),
        site_ids: group(:site_ids, @client.sites.empty? ? [] : all.filter_map { [ it.site.id.to_s, it.site.name ] if it.site })
      }
    end

    def group(key, pairs)
      options = pairs.uniq(&:first).sort_by { it[1].to_s.downcase }.map { |v, l| { value: v, label: l, on: @filters[key].include?(v) } }
      { shown: options.size > 1, options: }
    end

    def kpis(runs)
      soon = runs.count { it.status.in?(%w[scheduled on_the_way]) && it.occ.starts_at - @now <= NEXT }
      { trips_today: runs.count { it.status != "cancelled" }, running_now: runs.count { it.status == "running" }, next_2_hours: soon,
        needs_attention: runs.count { it.attention.any? } + route_changes.size, ended: runs.count { it.status == "ended" } }
    end

    # Route changes of the client's trips that start today or tomorrow and the driver has not seen (V9-D2), whatever the filters.
    def route_changes = @route_changes ||= RouteChanges::NotSeen.call(RouteChanges::NotSeen.of_client(@client.id, LiveViews.school_ids(@client)), now: @now)

    # The run is the driver's first with the change (maybe tomorrow's); it opens Route Changes, not the trip drawer.
    def change_item(late)
      run = late.runs.first
      { id: run.id, key: run.decorate.key, start_time_hm: run.start_time_hm, title: late.message(@now.to_date), status: "scheduled",
        attention: [ { code: "route_change_not_seen", message: late.why, route_change_id: late.id, from: late.date, drivers: late.drivers } ] }
    end

    def attention_item(run)
      { id: run.occ.id, key: run.key, start_time_hm: run.occ.start_time_hm, title: run.occ.decorate.title, status: run.status,
        attention: run.attention }
    end

    # Route lines of the runs not cancelled (two points or more) and the buses of the runs running or on the way.
    def map(runs)
      shown = runs.reject { it.status == "cancelled" }
      reports = LiveMap::DriverReports.new(shown.map { LiveMap.phone_account(it.occ) })
      { lines: shown.filter_map { { key: it.key, status: it.status, points: it.points } if it.points.size > 1 },
        buses: shown.filter_map { it.bus(reports) } }
    end
  end
end
