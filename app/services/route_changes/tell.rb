# Sends route changes to whoever is due (their time has come and they have not been told): the driver by bell + push, shuttle
# riders and School Bus parents by a Convoy App alert + push. One message per person per call, listing every change. Inside the
# company's tenant and time zone. The rows are locked, so the save and the job can both call it.
# What is said is the difference between the snapshot and the trip as it is now, so an edit made elsewhere since (a dry
# run's times) is in it, and a change that is gone (put back, trip deleted) is dropped.
module RouteChanges
  class Tell < ApplicationService
    Told = Data.define(:change, :items, :run)

    # Sends after the surrounding transaction commits: a save never fails, or rolls back, because of a message.
    def self.later(change)
      ActiveRecord.after_all_transactions_commit do
        call(ids: [ change.id ]) if change.due_now?
      rescue StandardError => e
        raise if Rails.env.test?

        Rails.error.report(e, handled: true, context: { source: "route_changes", route_change_id: change.id }) # the job tries again
      end
    end

    def initialize(ids:, now: Time.current)
      @ids = ids
      @now = now
    end

    # The ids of the changes it sent.
    def call
      RouteChange.transaction do
        changes = RouteChange.where(id: @ids).due(@now).order(:from_on, :id).lock.includes(:bus_request, trip: :trip_revisions, school_route: { plan: :school }).to_a
        changes = changes.filter_map { |change| refresh(change) }
        tell_drivers(changes.select { due?(it.tell_driver_at, it.driver_sent_at) })
        tell_others(changes.select { due?(it.tell_others_at, it.others_sent_at) })
        changes.map(&:id)
      end
    end

    private

    def due?(at, sent) = sent.nil? && at && at <= @now

    # { change, net, others: Diff::Result, audience }; nil when nothing is left to tell.
    Current = Data.define(:change, :net, :others, :audience) do
      delegate :id, :tell_driver_at, :driver_sent_at, :tell_others_at, :others_sent_at, to: :change
    end

    def refresh(change)
      trip = change.trip
      return change.destroy! && nil if trip&.discarded? || (trip&.last_date && trip.last_date < change.from_on)

      now = change.shape_now
      net = Diff.call(change.base, now)
      others = change.others_base ? Diff.call(change.others_base, now) : net
      return change.destroy! && nil if net.empty? && others.empty? && change.driver_sent_at.nil?

      RouteChanges.write_items(change, (net.empty? ? others : net).items)
      Current.new(change:, net:, others:, audience: Audience.new(change, now: @now))
    end

    # --- Drivers

    def tell_drivers(changes)
      people = Hash.new { |h, k| h[k] = [] }
      changes.each do |c|
        list = c.audience.drivers
        list.each do |member, run|
          RouteChanges.mark_told(c.change, member, run, @now)
          people[member] << Told.new(change: c.change, items: c.net.items, run:)
        end
        c.change.update!(driver_sent_at: @now, drivers_told: list.size)
      end
      people.each do |member, told|
        driving, rest = told.map { [ it, stops_ahead(it) ] }.partition { |_, stops| stops.any? }
        driving.each { |line, stops| RouteChanges.notify_driving(member, line, stops) }
        RouteChanges.notify_driver(member, rest.map(&:first), "route_changed") if rest.any?
      end
    end

    # What this edit changes at the points a run on the road still has to reach; [] when it has not started.
    def stops_ahead(told)
      return [] unless told.run.started_at

      OnRun.new(told.run, told.change.base, RouteChanges.shape_on(told.run)).ahead(told.run.stop_events)
    end

    # --- Riders and parents

    def tell_others(changes)
      rows = changes.flat_map do |c|
        # Its runs were cancelled: nobody travels with the change.
        list = if c.audience.runs.empty? then []
        else c.change.others == "riders" ? rider_rows(c) : parent_rows(c)
        end
        c.change.update!(others_sent_at: @now, others_told: list.map { it[:account] }.uniq.size)
        list
      end
      ConvoyApp::Alerts.write(rows.group_by { [ it[:account], it[:row][:text_key] ] }.values.map { |list| merged(list) })
    end

    def rider_rows(c)
      items = c.others.for_riders
      return [] if items.empty?

      trip = c.change.trip
      run = c.audience.runs.first
      c.audience.riders.map do |link|
        row = { kind: "route_change", text_key: "shuttle_route_changed", trip_id: trip.id, target: "shuttle_route", target_id: link.id,
                occurrence_id: run&.id, occurrence_date: run&.date }
        { account: link.app_account_id, change: c.change, row:, line: { trip: trip.title, from: c.change.from_on, one_day: c.change.one_day, items: } }
      end
    end

    # Each parent hears about their own children only.
    def parent_rows(c)
      return [] unless c.change.school_route

      route = c.change.school_route
      riders = c.others.riders
      stops = c.change.shape_now["stops"]
      was = c.change.told_base["stops"].flat_map { |s| s["riders"].map { |r| [ r["id"], s ] } }.to_h
      c.audience.kids(riders.keys.map(&:to_s)).flat_map do |rid, kid|
        stop = stops[riders[rid][:at]]
        old = was[rid]
        line = { child: kid.dependant.first_name, route: route.title, session: route.plan.session, from: c.change.from_on, one_day: c.change.one_day,
                 stop: stop["name"], at: stop["time"], was_stop: (old["name"] if old && old["name"] != stop["name"]), was: (old["time"] if old && old["time"] != stop["time"]),
                 new: old.nil? }
        kid.account_ids.map { |id| { account: id, change: c.change, row: { kind: "route_change", text_key: "school_route_changed", dependant_id: kid.dependant.id }, line: } }
      end
    end

    # One alert per person, opening the earliest change.
    def merged(list)
      first = list.first
      params = { changes: list.map { it[:line] } }
      first[:row].merge(app_account_id: first[:account], company_id: first[:change].company_id, params:,
                        dedupe_key: "route_change:#{first[:change].id}:#{Digest::SHA1.hexdigest(params.to_json)}:#{@now.to_i}")
    end
  end
end
