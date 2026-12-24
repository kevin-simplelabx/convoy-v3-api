# The names on a run with names (School Bus, School Run), for the Driver app (Attendance, All Passengers, Before You
# Go) and Trip History: each child with their pick-up and drop-off point (positions on Occurrences::Stops.detailed),
# what was recorded (occurrence_passengers: when, how and at which point they boarded and alighted, who marked it) and their state:
#   expected          on the list, not ticked yet
#   bus_not_required  the parent said so (Convoy App); School Bus only
#   not_boarding      marked before the trip (Edit Route)
#   boarded, not_boarded (ticked as not there), alighted
# School Bus: the route's riders and their Bus Not Required; when the rider is linked to a Convoy App child (dependant),
# that child's photo and has_pass (signed in on their own phone with Child Login: the rotating pass DriverApp::Scan checks). School Run: the route list the company uploaded (no photo). Other
# runs carry no names (counts only): [].
# Each child also has contact2 (the second parent contact, { name, phone }, School Run route lists) and marks: today's marks on
# this run, oldest first (occurrence_passenger_events: kind boarded | alighted | not_boarded | cleared | trip_skipped, at,
# position + point, how, by { name, role }), led by the parent's Bus Not Required from the Convoy App when there is one.
module Occurrences
  class Passengers < ApplicationService
    def initialize(occ, points:)
      @occ = occ
      @points = points
      @marks = occ.passenger_marks.index_by(&:passenger_key)
      @absences = {}
    end

    def call
      rows = if @occ.school_route then school_bus
      elsif @occ.trip&.school_run? then school_run
      else []
      end
      return rows if rows.empty?

      events = @occ.passenger_events.group_by(&:passenger_key)
      rows.map { it.merge(contact2: contact2(it), marks: marks_of(it[:id], events[it[:id]] || [])) }
    end

    # A School Bus run's list in the shape of the School Run Passenger List (SchoolRuns::Passengers): every stop with the
    # children of that stop (their pick-up in the morning, their drop-off in the afternoon) — for Trip History.
    def self.stop_list(occ)
      points = Stops.detailed(occ)
      rows = call(occ, points:)
      school = points.find { it[:school] }&.dig(:position)
      {
        list: occ.school_route.plan.name,
        stops: points.reject { it[:school] }.map do |p|
          kids = rows.select { (it[:pickup_position] == school ? it[:dropoff_position] : it[:pickup_position]) == p[:position] }
          { name: p[:name], time: p[:planned_time], students: kids.map { student(it, points) } }
        end
      }
    end

    # Trip History adds where a child got on / off when it was not their own point (off_point, flagged for the company).
    def self.student(row, points)
      { key: row[:id], name: row[:name], class_name: row[:level], parent_name: row[:parent_name], phone: PhoneNormalizer.display(row[:parent_phone]),
        phone2: PhoneNormalizer.display(row[:parent_phone2]), phone2_name: row[:parent_phone2_name], note: row[:note], status: row[:state], reason: row[:reason], boarded_at: row[:boarded_at],
        board_method: row[:board_method], alighted_at: row[:alighted_at], alight_method: row[:alight_method], by: row[:marked_by],
        off_point: off_point(row, points) }
    end

    # { board: { at, usual }, alight: { at, usual } } with point labels ("Point 3 | Blk 210 Bedok"), only for the off ones; nil when none.
    def self.off_point(row, points)
      out = {}
      out[:board] = { at: point_name(points, row[:board_position]), usual: point_name(points, row[:pickup_position]) } if row[:board_off_point]
      out[:alight] = { at: point_name(points, row[:alight_position]), usual: point_name(points, row[:dropoff_position]) } if row[:alight_off_point]
      out.presence
    end

    # "Point 3": the point's place in the trip's order (as the Driver app numbers them; on an afternoon run the school is Point 1).
    def self.point_label(points, position)
      i = points.index { it[:position] == position }
      i ? "Point #{i + 1}" : "another point"
    end

    def self.point_name(points, position)
      name = points.find { it[:position] == position }&.dig(:name)
      [ point_label(points, position), name ].compact.join(" | ")
    end

    private

    def contact2(row) = row[:parent_phone2].present? ? { name: row[:parent_phone2_name], phone: PhoneNormalizer.display(row[:parent_phone2]) } : nil

    def marks_of(key, events)
      names = @points.to_h { [ it[:position], it[:name] ] }
      list = events.map do |e|
        { kind: e.kind, at: e.at, position: e.position, point: names[e.position], how: e.how, by: { name: e.by_name, role: e.by_role } }
      end
      absence = @absences[key]
      list.unshift({ kind: "bus_not_required", at: absence.created_at, position: nil, point: nil, how: "bus_not_required",
                     by: { name: absence.reported_by.presence, role: "parent" } }) if absence
      list
    end

    def school_bus
      route = @occ.school_route
      plan = route.plan
      am = plan.session == "am"
      school_point = @points.find { it[:school] }[:position]
      rids = route.stops.flat_map { |s| s.riders.map(&:rid) }
      info = SchoolRider.of_school_on(plan.school, @occ.date).where(rid: rids).includes(:dependant).index_by(&:rid)
      passes = with_pass(plan.school_id, rids)
      absences = plan.school.rider_absences.where(date: @occ.date, rid: rids).index_by(&:rid)
      route.stops.each_with_index.flat_map do |stop, i|
        stop.riders.sort_by(&:rid).map do |r|
          rider = info[r.rid]
          absence = absences[r.rid]&.then { it.covers?(plan.session) ? it : nil }
          @absences[r.rid] = absence if absence
          mark = @marks[r.rid]
          # what was marked on the run wins (a child who came after all), then the parent's Bus Not Required
          { id: r.rid, name: rider&.name || r.rid, gender: rider&.gender, level: rider&.grade, address: rider&.address,
            parent_name: rider&.parent_name, parent_phone: rider&.parent_contact, parent_phone2: nil, parent_phone2_name: nil, note: rider&.remarks,
            photo: rider&.dependant&.decorate&.photo_info, has_pass: passes.include?(r.rid), pickup_position: am ? i : school_point, dropoff_position: am ? school_point : i,
            state: mark&.state || (absence ? "bus_not_required" : "expected"), reason: absence&.reason_text,
            **recorded(mark, am ? i : school_point, am ? school_point : i) }
        end
      end
    end

    # Rids whose Convoy App child (through the Family) is signed in on their own phone: the rotating pass DriverApp::Scan checks.
    def with_pass(school_id, rids)
      deps = FamilyRider.where(school_id:, rid: rids).where.not(dependant_id: nil).pluck(:dependant_id, :rid).to_h
      ChildSession.where(dependant_id: deps.keys).pluck(:dependant_id).to_set { deps[it] }
    end

    def school_run
      list = SchoolRuns::Passengers.call(@occ)[:stops]
      # route-list stops are matched to points by name, in order: the second stop of a name is the second point of it
      by_name = @points.reject { it[:waypoint] }.group_by { it[:name] }
      seen = Hash.new(0)
      pm = @occ.trip.session == "pm"
      school = pm ? @points.first : @points.last
      list.flat_map do |stop|
        same = by_name[stop[:name]] || []
        point = same[seen[stop[:name]]] || same.first || school
        seen[stop[:name]] += 1
        stop[:students].map do |st|
          { id: st[:key], name: st[:name], gender: nil, level: st[:class_name], address: nil, parent_name: st[:parent_name],
            parent_phone: st[:phone], parent_phone2: st[:phone2], parent_phone2_name: st[:phone2_name], note: st[:note], photo: nil, has_pass: false,
            pickup_position: (pm ? school : point)[:position], dropoff_position: (pm ? point : school)[:position],
            state: st[:status], reason: nil,
            **recorded(@marks[st[:key]], (pm ? school : point)[:position], (pm ? point : school)[:position]) }
        end
      end
    end

    # board_position / alight_position: the point where it was ticked; marks without one (office, older runs) count at the
    # child's own pick-up / drop-off point. board_off_point / alight_off_point: ticked at a point that is not the child's own.
    def recorded(mark, pickup, dropoff)
      boarded = mark&.state.in?(%w[boarded alighted])
      board = boarded ? (mark.board_position || pickup) : nil
      alight = mark&.state == "alighted" ? (mark.alight_position || dropoff) : nil
      { boarded_at: mark&.boarded_at, board_method: mark&.board_method, board_position: board, board_off_point: !board.nil? && board != pickup,
        alighted_at: mark&.alighted_at, alight_method: mark&.alight_method, alight_position: alight,
        alight_off_point: !alight.nil? && alight != dropoff, marked_by: mark&.marked_by }
    end
  end
end
