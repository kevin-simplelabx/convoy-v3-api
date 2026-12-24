# The points of a run in travel order, with their planned times: one place for Trip History, Live Map, Ops Control,
# reports, tracking links and the Driver app. A trip run takes its trip's stops in the run's direction (a shuttle's
# timetable, else each stop's time, else the start at the first stop) moved as the run moved on its date (Every Run From,
# calendar Changed Times / Early / Late, This Date Only: TripOccurrenceDecorator#stop_times does the same); a School Bus
# run takes its route's stops, moved by its This Date Only shift. `position` is the stop's index on that list (what
# occurrence_stop_events record).
module Occurrences
  module Stops
    module_function

    # [{ position, name, use, planned_time, planned_minute, lat, lng, note (driver only), rider_note (riders / parents) }]
    def planned(occ) = entries(occ).map(&:first)

    # The Driver app's points: planned plus the address, notes, photos, Street View, pick-up / drop-off, the road pins
    # after the stop (vias) and, for a School Bus run, the school (last in the morning, first in the afternoon).
    def detailed(occ)
      list = entries(occ).map do |base, stop|
        base.merge(stop_details(stop, occ))
      end
      return list unless occ.school_route

      am = occ.school_route.plan.session == "am"
      point = school_point(occ, list.size).merge(photos: [], street_view_url: nil, vias: [])
      list.each { |s| s.merge!(pickup: am, dropoff: !am) }
      am ? list + [ point ] : [ point ] + list
    end

    # The Driver app's points without the details (Ops Overview): planned + pickup / dropoff / waypoint / school, the
    # school added as in detailed. Point n = index + 1.
    def points(occ)
      list = planned(occ)
      if occ.school_route
        am = occ.school_route.plan.session == "am"
        list.each { |s| s.merge!(pickup: am, dropoff: !am, waypoint: false, school: false) }
        point = school_point(occ, list.size)
        return am ? list + [ point ] : [ point ] + list
      end
      list.each { |s| s.merge!(pickup: s[:use].in?(%w[pu both]), dropoff: s[:use].in?(%w[do both]), waypoint: s[:use] == "via", school: false) }
    end

    # A School Bus run's school as a point: the drop-off in the morning (last), the pick-up in the afternoon (first).
    def school_point(occ, position)
      school = occ.school_route.plan.school
      am = occ.school_route.plan.session == "am"
      { position:, name: school.name, use: am ? "do" : "pu", planned_time: Clock.hm(am ? occ.end_time : occ.start_time),
        planned_minute: am ? occ.end_time : occ.start_time, lat: school.lat, lng: school.lng, note: nil, rider_note: nil,
        address: [ school.address, school.postal && "Singapore #{school.postal}" ].compact_blank.join(", ").presence,
        school: true, pickup: !am, dropoff: am, waypoint: false }
    end

    def entries(occ)
      if occ.school_route
        return occ.school_route.stops.each_with_index.map do |s, i|
          minute = s.scheduled_time && s.scheduled_time + occ.shift_minutes
          [ { position: i, name: s.name, use: nil, planned_time: Clock.hm(minute), planned_minute: minute, lat: s.lat, lng: s.lng,
              note: nil, rider_note: nil }, s ]
        end
      end
      trip = occ.trip
      return [] unless trip

      times = occ.trip_run ? occ.trip_run.stop_minutes : []
      base = occ.trip_run&.start_time || trip.start_time
      moved = shift(occ, trip)
      direction = occ.trip_run&.direction || 1
      day = 0
      prev = nil
      trip.stops_in(direction).each_with_index.map do |s, i|
        minute = times[i] || s.scheduled_time || (base if i.zero?)
        # Stop times have no day: one 12 h or more before the stop before is the next day (23:40 then 00:20 = 1460),
        # as Trip#timed_stops.
        if minute
          day += 1440 if prev && minute + day <= prev - 720
          minute += day
          prev = minute
        end
        minute += moved if minute
        [ { position: i, name: s.name_in(direction), use: s.use_in(direction), planned_time: Clock.hm(minute), planned_minute: minute, lat: s.lat, lng: s.lng,
            note: s.driver_note, rider_note: s.rider_note }, s ]
      end
    end

    # Minutes the run moved from its trip / timetable time on its date. A handover's second part starts at the handover,
    # so it is read from the end, which both parts keep moved by the whole shift.
    def shift(occ, trip)
      return occ.start_time - (occ.trip_run&.start_time || trip.start_time) if occ.part == 1

      occ.end_time - (occ.trip_run&.end_time || trip.end_time)
    end

    def stop_details(stop, occ)
      return school_stop_details(stop) if stop.is_a?(SchoolRouteStop)

      direction = occ.trip_run&.direction || 1
      use = stop.use_in(direction)
      { address: stop.address, school: false, pickup: use.in?(%w[pu both]), dropoff: use.in?(%w[do both]), waypoint: use == "via",
        photos: stop.photos.map { it.decorate.photo_info }, street_view_url: stop.street_view_url,
        vias: stop.vias_in(direction) }
    end

    # A School Bus stop's photo and Street View come from the Stop Library (the point the route uses, else the stop's
    # primary point).
    def school_stop_details(stop)
      point = stop.stop_point || stop.stop&.points&.find(&:primary)
      photo = point&.photo.present? ? [ point.decorate.photo_info ] : []
      { address: nil, school: false, waypoint: false, photos: photo, street_view_url: point&.street_view_url, vias: [] }
    end
  end
end
