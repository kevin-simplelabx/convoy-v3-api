# The Live Ops trip drawer (V5-D1): the run's row plus the client, vehicle (make, model), driver with mobile, passengers,
# when it started / starts, and its stops (name, address, time; the first / last fall back to the run's start / end).
# Only a run of the view's client today; Open in Scheduler uses `date` + `key`.
module LiveViews
  class RunDetail < ApplicationService
    def initialize(view:, key:, now: Time.current)
      @view = view
      @key = key.to_s
      @now = now
    end

    def call
      run = LiveViews.runs(@view.client, now: @now).find { it.key == @key }
      raise ActiveRecord::RecordNotFound, "That trip is not in this view today" unless run

      occ = run.occ
      bus = occ.vehicle
      run.row.merge(
        client: { id: @view.client.id, name: @view.client.name },
        vehicle: bus && { id: bus.id, plate: bus.plate, make: bus.make, model: bus.model, ownership: bus.ownership },
        driver: run.driver&.slice(:kind, :id, :name, :phone), pax: occ.pax, when: timing(run), stops: stops(occ),
        position: run.bus&.slice(:lat, :lng, :source, :recorded_at, :device_status, :location_off, :off_shift_since, :heading)
      )
    end

    private

    # { started_minutes_ago } while running, { due_minutes_ago } when not started, { starts_in_minutes } before the start, else {}.
    def timing(run)
      occ = run.occ
      case run.status
      when "running" then { started_minutes_ago: [ ((@now - (occ.started_at || occ.starts_at)) / 60).floor, 0 ].max }
      when "not_started" then { due_minutes_ago: [ ((@now - occ.starts_at) / 60).floor, 0 ].max }
      when "scheduled", "on_the_way" then { starts_in_minutes: run.starts_in }
      else {}
      end
    end

    # In travel order; a School Bus route with its school (last in the morning, first in the afternoon).
    def stops(occ)
      list = Occurrences::Stops.entries(occ).map do |base, stop|
        base.slice(:name, :planned_minute).merge(address: stop.try(:address), lat: base[:lat]&.to_f, lng: base[:lng]&.to_f)
      end
      if occ.school_route
        school = Occurrences::Stops.school_point(occ, list.size)
        point = school.slice(:name, :planned_minute, :address).merge(lat: school[:lat]&.to_f, lng: school[:lng]&.to_f)
        list = occ.school_route.plan.session == "am" ? list + [ point ] : [ point ] + list
      end
      list.each_with_index.map do |s, i|
        minute = s[:planned_minute] || (occ.start_time if i.zero?) || (occ.end_time if i == list.size - 1)
        { number: i + 1, name: s[:name], address: s[:address].presence, time: Clock.hm(minute), lat: s[:lat], lng: s[:lng] }
      end
    end
  end
end
