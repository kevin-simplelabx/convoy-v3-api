class TripOccurrenceDecorator < ApplicationDecorator
  # Stable key of the run for the front end (same across re-syncs): t<trip>|date|run|slot|part or r<route>|date|0|1|1.
  def key = [ trip_id ? "t#{trip_id}" : "r#{school_route_id}", date.iso8601, trip_run_id || 0, slot_no, part ].join("|")

  # Convoy OS view of the run's driver. `preferred_name: true` adds the driver's own Preferred Name (reads driver_account: load it).
  def driver_info(preferred_name: false)
    if driver then { kind: "own", id: driver.id, name: driver.name, phone: driver.phone, photo: driver.decorate.photo_thumb }.merge(preferred(driver, preferred_name))
    elsif operator_driver then { kind: "operator", id: operator_driver.id, name: operator_driver.name, phone: operator_driver.phone, photo: operator_driver.decorate.photo_thumb }.merge(preferred(operator_driver, preferred_name))
    elsif driver_name.present? then { kind: "replacement", id: nil, name: driver_name, phone: PhoneNormalizer.display(driver_phone), photo: nil }
    elsif vehicle&.driver_name.present? then { kind: "external", id: nil, name: vehicle.driver_name, phone: PhoneNormalizer.display(vehicle.driver_phone), photo: nil }
    end
  end

  def preferred(person, wanted) = wanted ? { preferred_name: person.preferred_name } : {}
  private :preferred

  # This Date Only (V5-A2): { from (the usual time, V8-R6: before calendar shifts too), to, minutes (this date's shift), note, by, at, files_count }, + files [{ id, name, size,
  # content_type, url }] with files: true (the drawer); nil at the usual time. A shift made before V5-A2 has no row: by / at nil.
  def time_change_info(files: false)
    return if shift_minutes.zero?

    change = object.time_change
    info = { from: usual_start_time_hm, to: start_time_hm, minutes: shift_minutes, note: change&.note,
             by: change&.changed_by&.name, at: change&.changed_at, files_count: change&.files_count.to_i }
    return info unless files

    info.merge(files: (change&.files || []).map { { id: it.id }.merge(it.decorate.file_info(:file)) })
  end

  # The driver as the company's customers see them (Client Portal, Convoy App, tracking link): Display Name, else the first name,
  # and the Display Photo, else the photo the driver shared: { name, phone, photo }, never the id, the full name or another
  # company's Display Name. Typed names (replacement, external) have no Display Name, so their first name shows.
  def customer_driver_info
    if (d = driver || operator_driver) then { name: d.customer_name, phone: d.phone, photo: d.decorate.customer_photo_thumb }
    elsif driver_name.present? then { name: driver_name.split.first, phone: PhoneNormalizer.display(driver_phone), photo: nil }
    elsif vehicle&.driver_name.present? then { name: vehicle.driver_name.split.first, phone: PhoneNormalizer.display(vehicle.driver_phone), photo: nil }
    end
  end

  # The vehicle type this slot asks for (requirements in order, one per vehicle): "No vehicle" rows show it.
  def required_vehicle_type
    return nil unless trip

    trip.vehicle_requirements.sort_by(&:id).flat_map { |r| [ r.vehicle_type ] * r.count }[slot_no - 1]&.name
  end

  def customer = trip ? trip.service_for.presence || client&.name : client&.name

  # Second line of a trip search row: "TID100123 | Client for End Customer".
  def search_sub
    names = [ client&.name, trip&.service_for ].compact_blank.uniq.join(" for ")
    [ trip_label, names ].compact_blank.join(" | ")
  end

  def ends_next_day = end_time >= 1440
  def title = school_route ? school_route.title : trip.title
  def route_text = school_route ? "#{school_route.plan.session_name} | #{pax} riders" : trip.decorate.route_text
  # The run's stops in travel order, [{ name, address, use, time }] (hover card; the front end also builds "A > +N > B" from them,
  # format.js routeSum / street). `use` is pu / do / both / via. `time` is "HH:MM" or nil: a shuttle run's time at the stop; on
  # other trips the stop's own time, else the run start on the first stop and the end on the last; none on a handover's second part.
  # School Bus route runs list their stops with `riders`, and the school (last on AM, first on PM).
  def route_stops
    return school_route_stops if school_route
    return [] unless trip

    direction = trip_run&.direction || 1
    stops = trip.stops_in(direction)
    times = stop_times(stops)
    stops.each_with_index.map { |s, i| { name: s.name_in(direction), address: s.address, use: s.use_in(direction), time: Clock.hm(times[i]) } }
  end

  def recurring = school_route ? true : trip.recurring?
  # The route colour stripe on a shuttle's cards (nil for other runs).
  def color = trip&.corporate_shuttle? ? trip.route_color : nil
  def school = school_route&.plan&.school

  # The drawer's Standby Area row for this run ("At the first pick-up point. Report by 13:45 (15 min before the pick-up)",
  # or the place | Report by …; "Not needed for this run" when needed is false), with what the driver recorded.
  def standby_row
    s = trip&.standby or return nil
    return nil if school_route_id

    info = Occurrences::Standby.for(object)
    return { needed: false, same: s.same } unless info

    { needed: true, same: s.same, at_first_point: info.at_first_point, location: s.location, address: s.address, note: s.note,
      lat: s.lat, lng: s.lng, minutes: info.minutes, report_time: info.report_time, pickup_time: info.pickup_time,
      first_point: info.first_point&.dig(:name), arrived_at: standby_arrived_at, left_at: standby_left_at, skipped_at: standby_skipped_at }
  end

  # Drawer of a School Bus route run: school, plan, regular bus, attendant, stops with riders.
  def route_detail
    return nil unless school_route

    r = school_route
    regular = r.regular_vehicle_id(date)
    {
      school: { id: school.id, name: school.name, short_name: school.short }, plan: { id: r.plan.id, name: r.plan.name, session: r.plan.session_name },
      label: r.label, riders: r.riders_count, regular_vehicle_id: regular, regular_plate: regular && Vehicle.find_by(id: regular)&.plate,
      attendant: r.attendant&.slice(:id, :name, :phone),
      replacement: route_replacement,
      stops: r.stops.map { |s| { name: s.name, time: Clock.hm(route_stop_minute(s)), riders: s.riders_count, lat: s.lat, lng: s.lng } }
    }
  end

  private

  # The route's replacement bus for this date (the box in the drawer, "Covered by <plate>"): `plate` and `operator` are the covering
  # bus's.
  def route_replacement
    rep = school_route.replacement_on(date)
    return nil unless rep

    rep.slice(:id, :vehicle_id, :starts_on, :ends_on, :arranged_by, :daily_rate, :reason)
       .merge(plate: rep.vehicle.plate, operator: rep.vehicle.operator&.slice(:id, :name))
  end

  # A School Bus route stop's time on this date: the route plan's time moved by the run's This Date Only shift.
  def route_stop_minute(stop) = stop.scheduled_time && stop.scheduled_time + shift_minutes

  # Minutes at each stop on this date, moved with the run (This Date Only shift, calendar change).
  def stop_times(stops)
    return [] if part > 1

    base = trip_run&.start_time || trip.start_time
    times = trip_run ? trip_run.stop_minutes : stops.map(&:scheduled_time)
    unless trip_run || stops.size < 2
      times[0] ||= base
      times[-1] ||= trip.end_time
    end
    times.map { it && it + start_time - base }
  end

  def school_route_stops
    am = school_route.plan.session_am?
    list = school_route.stops.map { |s| { name: s.name, address: nil, use: am ? "pu" : "do", time: Clock.hm(route_stop_minute(s)), riders: s.riders_count } }
    school = { name: self.school.name, address: self.school.address, use: am ? "do" : "pu", time: Clock.hm(am ? end_time : start_time), riders: nil }
    am ? list + [ school ] : [ school ] + list
  end
end
