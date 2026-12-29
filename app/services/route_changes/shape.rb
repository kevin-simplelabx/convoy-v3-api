# A trip or School Bus route as the driver and the people on board know it: times, stops with their students, shuttle runs,
# days, date, hours, standby, flight, notes. Never price, client, bus or parents' numbers. A plain hash (kept as JSON on the
# change), so a trip that is not saved yet (the preview) and one saved last week compare the same way.
#   Shape.of(trip)               the trip standing on a revision, also with unsaved edits
#   Shape.of_route(route, date)  a SchoolRoute; the school is its last stop (morning) or first (afternoon)
#   end: when the trip ends, for the driver only (V9-D1; not a line of the change: Diff leaves it out; missing on older rows)
module RouteChanges
  module Shape
    # What a revision is loaded with to be read here.
    ROWS = [ :standby, { stops: :students, runs: :times } ].freeze

    module_function

    def of(trip)
      revision = trip.trip_revision
      shuttle = trip.corporate_shuttle?
      { kind: trip.kind, repeats: trip.recurring?, date: (trip.starts_on&.iso8601 unless trip.recurring?), days: revision.days,
        hours: (revision.hours.to_f if trip.disposal?), end: revision.end_time && revision.end_time % 1440, stops: stops(trip, revision),
        back_stops: (revision.stops_in(2).map(&:name) if shuttle && revision.shuttle_separate_return?),
        both_ways: shuttle && revision.shuttle_return?, runs: shuttle ? runs(revision) : nil, standby: standby(revision),
        flight: (revision.slice(:flight_number, :flight_time, :terminal).transform_values(&:presence) if trip.airport_transfer?),
        notes: revision.notes.to_s.strip.presence }.as_json
    end

    def of_route(route, date)
      am = route.plan.session == "am"
      rows = route.stops.includes(:riders).order(:position).to_a
      names = SchoolRider.of_school_on(route.school, date).where(rid: rows.flat_map { |s| s.riders.map(&:rid) }).index_by(&:rid)
      stops = rows.map do |s|
        { id: s.id, name: s.name, time: s.scheduled_time, lat: s.lat, lng: s.lng,
          riders: s.riders.sort_by(&:rid).map { |r| rider(r.rid, names[r.rid]&.name || r.rid, names[r.rid]&.grade, names[r.rid]&.parent_contact, names[r.rid]&.parent_name) } }
      end
      school = { id: nil, name: route.school.name, time: am ? route.end_time : route.start_time, lat: route.school.lat, lng: route.school.lng, riders: [] }
      { kind: "school_route", repeats: true, date: nil, days: route.plan.days, end: route.end_time, stops: am ? [ *stops, school ] : [ school, *stops ] }.as_json
    end

    # The first stop's time is the start; the others' count only where the form sets them (School Run, Set times at each stop).
    def stops(trip, revision)
      timed = trip.school_run? || (trip.ad_hoc? && revision.stop_times_set?)
      revision.stops_in(1).each_with_index.map do |s, i|
        time = i.zero? ? revision.start_time || s.scheduled_time : (s.scheduled_time if timed)
        { id: s.line_id, name: s.name.to_s.strip, time: time && time % 1440, lat: s.lat, lng: s.lng, riders: trip.school_run? ? students(s) : [] }
      end
    end

    def students(stop)
      stop.students.reject { it.marked_for_destruction? || it.name.blank? }.sort_by { [ it.position.to_i, it.id.to_i ] }
          .map { rider(it.key, it.name, it.class_name, it.phone, it.parent_name) }
    end

    # family: one per parent (their number, else name), as a digest: the number itself is not copied here.
    def rider(id, name, class_name, phone, parent)
      family = [ phone.to_s.delete("^0-9"), parent, id, name ].map { it.to_s.strip.downcase }.find(&:present?)
      { id:, name: name.to_s.strip, class: class_name.to_s.strip.presence, family: Digest::SHA1.hexdigest(family.to_s)[0, 16] }
    end

    # { "1" => [[minutes in travel order], ...], "2" => ... }
    def runs(revision)
      kept = revision.kept_runs.sort_by { [ it.direction, it.position.to_i ] }.group_by(&:direction)
      [ 1, 2 ].to_h { |way| [ way, (kept[way] || []).map { it.times_input || it.stop_minutes } ] }
    end

    def standby(revision)
      leg = revision.standby
      return if leg.nil? || leg.marked_for_destruction?

      { place: (leg.name.to_s.strip unless leg.at_stop?), minutes: leg.minutes }
    end
  end
end
