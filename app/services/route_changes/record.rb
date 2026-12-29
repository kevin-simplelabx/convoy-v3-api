# Writes the route change of a save, inside the caller's transaction (which holds the trip's occurrence lock) and after the runs
# are synced. nil when the people on the bus have nothing to hear about.
# - Edits of the same trip from the same date merge while the driver has not been told (Q11): the change keeps the snapshot from
#   before the first one, its lines are the net difference, and an edit back to the start takes it away. A one-off has one date,
#   so its edits merge whatever date they move it to. Another date, or already told = a new change.
# - Riders / parents told before the driver: they hear only what is new since then (others_base); nothing new for them = still told.
# - on_road: a run under way follows the new route, so its driver is told now, whatever was picked.
module RouteChanges
  class Record < ApplicationService
    # base: Shape before this edit. tell: see TellTimes (nil on a merge = the times already set stay).
    def initialize(source:, base:, from:, user:, trip: nil, school_route: nil, one_day: false, tell: nil, on_road: false, bus_request: nil, now: Time.current)
      @source = source
      @route = trip ? { trip: } : { school_route: }
      @base = base
      @from = from
      @one_day = one_day
      @user = user
      @tell = tell
      @on_road = on_road
      @bus_request = bus_request
      @now = now
    end

    def call
      change = waiting || RouteChange.new(source: @source, base: @base, bus_request: @bus_request, created_by: @user, company: route.company, **@route)
      merging = change.persisted?
      earlier = others_still_waiting unless merging
      change.others_base = earlier.told_base if earlier
      change.assign_attributes(from_on: @from, one_day: @one_day)
      change.association(:trip).target = route if @route[:trip]
      now = change.shape_now
      net = Diff.call(change.base, now)
      @others_base = change.others_sent_at ? @base : change.others_base
      others = @others_base ? Diff.call(@others_base, now) : net
      news = others_of(others)
      return drop(change) if net.empty? && news.nil?

      audience = Audience.new(change, now: @now)
      return if @from <= Date.current && audience.runs.empty? # it has run: a correction, nobody to tell
      times = TellTimes.new(change, audience, @tell, now: @now)
      set_others(change, others, news, times, audience) if news || change.others_sent_at.nil?
      change.tell_driver_at = driver_at(change, net, times, audience)
      change.save!
      earlier&.update!(others_mode: "none", tell_others_at: nil)
      RouteChanges.write_items(change, (net.empty? ? others : net).items)
      change
    end

    private

    def route = @route.values.first

    # The change still unsent this edit belongs to (a trip without a driver: until its riders or parents were told).
    def waiting
      mine = RouteChange.where(driver_sent_at: nil, **@route).where("tell_driver_at IS NOT NULL OR others_sent_at IS NULL")
      mine = mine.where(from_on: @from, one_day: @one_day) if @route[:school_route] || route.recurring?
      mine.order(:id).last
    end

    # The driver knows an earlier edit of this date, the others still wait for it: they hear about both at once, from this change.
    def others_still_waiting = RouteChange.where(@route).others_waiting.where(from_on: @from, one_day: @one_day).order(:id).last

    def drop(change)
      change.destroy! if change.persisted?
      nil
    end

    # Back to what the driver knows (net empty, only the others were told otherwise): nothing for the driver.
    def driver_at(change, net, times, audience)
      return if net.empty?
      return @now if @on_road
      return change.tell_driver_at if @tell.nil? && change.persisted? && still_good?(change.tell_driver_at, audience)

      times.driver_at
    end

    def set_others(change, diff, news, times, audience)
      keep = @tell.nil? && news && change.others == news && change.others_waiting? && (change.others_mode == "now" || still_good?(change.tell_others_at, audience))
      change.assign_attributes(others: news, others_base: @others_base, others_sent_at: nil, families: news == "parents" ? families_of(diff) : 0)
      change.others_mode, change.tell_others_at = times.others unless keep
    end

    def still_good?(at, audience) = at && at > @now && at < audience.before

    # Not the family whose own request it is: they hear about the request.
    def families_of(diff)
      rid = @bus_request&.school_rider&.rid or return diff.families
      diff.riders.except(rid).values.map { it[:family] }.uniq.size
    end

    def others_of(diff)
      if @route[:school_route] then ("parents" if families_of(diff).positive?)
      elsif route.school_run? then ("parents" if diff.families.positive?)
      elsif route.corporate_shuttle? then ("riders" if diff.for_riders.any?)
      end
    end
  end
end
