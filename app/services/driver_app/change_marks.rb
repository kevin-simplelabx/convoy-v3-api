# Route changes in the Driver app (V9-D1; prototype logic/route-change.js forTrip / coming, rcVals): what each run card, Trip Details and the top of
# Drive say about a change of the trip's route. One per request: the changes are read once, the comparison only for a day that is shown.
#   on(occ)      the change this run is the first to run with, null on any other
#   coming(occ)  on an earlier run: the next change of the same trip (School Bus: same school, session and route label, as a new plan
#                gives the route a new id)
#   upcoming     every coming first day of this driver, from today on
#   dates        their dates
#   details(occ) What Changed: who joins, moves, leaves; marks(occ): per point
# Nothing on a run that is over, cancelled, skipped or handed to another driver. A relief driver has the same marks.
module DriverApp
  class ChangeMarks
    SHOWN = %w[scheduled on_the_way started].freeze

    def initialize(member, now: Time.current)
      @member = member
      @now = now
    end

    def on(occ)
      day = day_on(occ)
      day && summary(day, occ)
    end

    def coming(occ)
      return unless shown?(occ)

      day = days.find { |d| d.date > occ.date && key(d.runs.first) == key(occ) } or return
      mine = runs(day)
      summary(day, mine.find { it.trip_run_id == occ.trip_run_id } || mine.first)
    end

    def upcoming = days.select { it.date >= @now.to_date }.map { summary(it, runs(it).first) }

    # The days with a first run (the amber dots of Plan).
    def dates = days.map(&:date)

    def details(occ)
      day = day_on(occ) or return
      change = compared(day, occ)
      { **summary(day, occ), last_day: last_day(day), joins: change.joins, moves: change.moves, leaves: change.leaves }
    end

    # { position => { was_at:, was:, is_new: } }
    def marks(occ) = day_on(occ)&.then { compared(it, occ).marks } || {}

    # For the bell: { change id => { seen_at:, open: } }; open: not seen yet, and the first day still ahead for this driver.
    def states(ids)
      return {} if ids.empty?

      seen = RouteChangeTrip.where(route_change_id: ids, **DriverNotification.member_key(@member)).pluck(:route_change_id, :seen_at).to_h
      open = days.select { it.date >= @now.to_date }.flat_map { it.changes.map(&:id) }.to_set
      ids.to_h { [ it, { seen_at: seen[it], open: seen[it].nil? && open.include?(it) } ] }
    end

    private

    # The days this driver has a run to drive on. From yesterday: a run over midnight.
    def days
      @days ||= begin
        range = (@now.to_date - 1)..Occurrences::Sync.horizon
        mine = TripOccurrence.for_driver(@member).where(date: range)
        changes = RouteChange.where(trip_id: mine.where.not(trip_id: nil).select(:trip_id))
                             .or(RouteChange.where(school_route_id: mine.where.not(school_route_id: nil).select(:school_route_id)))
        ::RouteChanges::FirstDays.call(changes, range).select { runs(it).any? }
      end
    end

    def runs(day) = day.runs.select { Runs.mine?(it, @member) && shown?(it) }
    def shown?(occ) = SHOWN.include?(Runs.status(occ, @member))
    def day_on(occ) = shown?(occ) ? days.find { it.date == occ.date && key(it.runs.first) == key(occ) } : nil

    def key(occ)
      return occ.trip_id unless occ.school_route_id

      plan = occ.school_route.plan
      [ plan.school_id, plan.session, occ.school_route.label ]
    end

    def summary(day, run)
      change = compared(day, run)
      row = day.row(DriverNotification.member_key(@member))
      { id: day.id, from: day.date, one_day: day.one_day, by: day.created_by&.shown_name, at: day.at, run_id: run.id, title: day.title, direction: Runs.direction(run),
        start_time: run.start_time_hm, end_time: run.end_time_hm, status: Runs.status(run, @member), **change.ends, counts: change.counts, more: change.more, seen_at: row&.seen_at }
    end

    def compared(day, run)
      @compared ||= {}
      @compared[[ day.id, run.id ]] ||= ::RouteChanges::OnRun.new(run, day.base, ::RouteChanges.shape_on(run))
    end

    # The last run before the change, for "Last day Fri 1 Jan"; null for one day (they are back the day after).
    def last_day(day)
      return if day.one_day

      run = day.runs.first
      before = TripOccurrence.where.not(status: ::RouteChanges::FirstDays::NOT_DRIVEN).where(date: (day.date - ::RouteChanges::FirstDays::WITHIN)...day.date)
      return before.where(trip_id: run.trip_id).maximum(:date) if run.trip_id

      plan = run.school_route.plan
      before.joins(school_route: :plan).where(school_routes: { label: run.school_route.label }, school_plans: { school_id: plan.school_id, session: plan.session }).maximum(:date)
    end
  end
end
