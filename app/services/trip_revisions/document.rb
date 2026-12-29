# A revision as one flat hash of { [part, ...stable keys] => value } (V9-R2): stops and timings by line, students by key,
# buses by slot number, vehicle types, legs by kind, price cells by row and column. Two revisions of a trip compare with one
# diff, and what an edit changed can be written onto the trip's other revisions (Apply).
#   ["col", "price"] · ["stop", line, "name"] · ["student", key, "phone"] · ["run", line, "times"] · ["bus", 1] · ...
module TripRevisions
  module Document
    # What the people on the bus need to hear about, as the prototype's trip-changes.js lists it: times, days, stops, students,
    # shuttle runs, standby, flight, notes. An edit with none of these (price, vehicles, attendant, a stop's pin or photo)
    # has no date: it is for every date still to run.
    ROUTE_COLUMNS = %w[start_time hours days notes flight_number flight_time terminal shuttle_return shuttle_separate_return direction].freeze
    ROUTE_KEYS = { "stop" => %w[direction position name scheduled_time], "student" => %w[line name], "run" => %w[direction position start_time end_time times],
                   "standby" => %w[at minutes name] }.freeze

    SKIP = %w[id company_id trip_id trip_revision_id line_id kind trip_stop_id trip_run_id trip_run_group_id created_at updated_at].freeze

    module_function

    def of(revision)
      out = TripRevision::COLUMNS.to_h { [ [ "col", it ], revision[it] ] }
      line_of = revision.stops.to_h { [ it.id, it.line_id ] }
      revision.stops.each { |s| stop(out, s) }
      revision.runs.each { |r| run(out, r, line_of) }
      revision.legs.each { |l| fields(l).each { |f, v| out[[ l.kind, f ]] = v } && photos(out, l, l.kind) }
      revision.vehicle_slots.each { out[[ "bus", it.slot_no ]] = [ it.vehicle_id, it.price ] }
      revision.vehicle_requirements.each { out[[ "need", it.vehicle_type_id ]] = it.count }
      run_line = revision.runs.to_h { [ it.id, it.line_id ] }
      revision.price_cells.each { out[[ "price", it.direction, run_line[it.trip_run_id], it.slot_no ]] = it.amount }
      out[[ "groups" ]] = groups(revision)
      out
    end

    # { key => [before, after] }; a key one side does not have is nil there.
    def diff(before, after) = (before.keys | after.keys).filter_map { [ it, [ before[it], after[it] ] ] if before[it] != after[it] }.to_h

    def route?(key)
      return ROUTE_COLUMNS.include?(key[1]) if key[0] == "col"

      ROUTE_KEYS[key[0]]&.include?(key.last) || false
    end

    def stop(out, s)
      fields(s).each { |f, v| out[[ "stop", s.line_id, f ]] = v }
      photos(out, s, "stop", s.line_id)
      s.students.each do |st|
        fields(st).each { |f, v| out[[ "student", st.key, f ]] = v }
        out[[ "student", st.key, "line" ]] = s.line_id
      end
    end

    def run(out, r, line_of)
      fields(r).each { |f, v| out[[ "run", r.line_id, f ]] = v }
      out[[ "run", r.line_id, "times" ]] = r.times.to_h { [ line_of[it.trip_stop_id], it.time ] }.sort.to_h
      r.slots.each { out[[ "run_bus", r.line_id, it.slot_no ]] = [ it.vehicle_id, it.unassigned ] }
    end

    # The slots that move together, as [[line, slot], ...] per group.
    def groups(revision)
      revision.runs.flat_map { |r| r.slots.select(&:trip_run_group_id).map { [ it.trip_run_group_id, [ r.line_id, it.slot_no ] ] } }
              .group_by(&:first).values.map { |list| list.map(&:last).sort }.sort
    end

    # A file is the same when its name, size and place are (a copied revision has its own rows).
    def photos(out, record, *key)
      return if record.photos.empty?

      out[[ *key, "photos" ]] = record.photos.sort_by { [ it.position, it.id ] }.map { [ it[:file], it.byte_size ] }
    end

    def fields(record) = record.attributes.except(*SKIP)
  end
end
