# Run cards for Drive (Today / Tomorrow), Plan (a day) and the floating on-going trip: time, route, direction, client,
# points, standby (the P line), expected passengers, status, New, the main contractor's app. School Bus cards count the route's children less Bus Not Required.
module DriverApp
  class RunList < ApplicationService
    # marks: ChangeMarks of the request, when the caller has them already.
    def initialize(member:, runs:, marks: nil)
      @member = member
      @runs = runs
      @marks = marks || ChangeMarks.new(member)
    end

    def call = @runs.map { card(it) }

    def card(occ)
      planned = Occurrences::Stops.planned(occ)
      points = with_school(occ, planned.reject { it[:use] == "via" })
      vehicle = occ.vehicle
      mine = Runs.mine?(occ, @member)
      status = Runs.status(occ, @member)
      kind = Runs.kind(occ)
      repeat = Runs.repeat(occ.trip)
      {
        id: occ.id, date: occ.date, start_time: occ.start_time_hm, end_time: occ.end_time_hm, starts_at: occ.starts_at, ends_at: occ.ends_at,
        trip_label: occ.trip_label, title: occ.school_route&.title || occ.trip&.title, label: occ.school_route&.label || occ.trip&.label,
        kind:, kind_label: Runs.kind_label(kind, repeat), repeat:, direction: Runs.direction(occ), client: Runs.client(occ),
        status:, status_label: Runs::STATUS_LABELS[status], seen: occ.driver_seen_at.present? || !mine,
        assigned_at: (occ.driver_assigned_at if mine), assigned_after_start: Runs.assigned_after_start?(occ, @member),
        started_at: occ.started_at, ended_at: occ.finished_at, office_done: office_done(occ), gps_off_at: occ.gps_off_at, early_min: occ.early_min, late_min: occ.late_min, driver_end: driver_end(occ),
        points_count: points.size, first_point: points.first&.dig(:name), last_point: points.last&.dig(:name),
        standby: Runs.standby(occ, points: planned), **legs(occ, planned), attendant_line: Runs.attendant_line(occ, points: planned),
        start_opens_at: Runs.start_opens_at(occ, points: planned), expected_pax: expected(occ), requires: Runs.requires(occ), contractor: Runs.contractor(occ), partner_app: Runs.partner_app(occ), vehicle: vehicle && { id: vehicle.id, plate: vehicle.plate },
        replaced_by: (status == "replaced" ? replaced_by(occ) : nil), dry_run: DryRun.info(occ), time_change: Runs.time_change(occ),
        # V8-A3: the cancelled card and the back-on line ({ at, by }; null otherwise).
        cancelled: (Runs.cancel_info(occ, :cancelled) if status == "cancelled"), back: (Runs.cancel_info(occ, :back) unless occ.cancelled?),
        # V9-D1: the change this run starts with; on an earlier run, the next one on the same route.
        route_change: @marks.on(occ), next_route_change: @marks.coming(occ)
      }
    end

    private

    # V8-R1: legs_before / legs_after (standby and the bus attendant; Runs.legs).
    def legs(occ, planned, detail: false) = Runs.legs(occ, points: planned, detail:).then { { legs_before: it[:before], legs_after: it[:after] } }

    def with_school(occ, points)
      return points unless occ.school_route

      school = { name: occ.school_route.plan.school.name }
      occ.school_route.plan.session == "am" ? points + [ school ] : [ school ] + points
    end

    # Children on the list less Bus Not Required (School Bus), else the planned passengers of the run.
    def expected(occ)
      return occ.pax unless occ.school_route

      session = occ.school_route.plan.session
      rids = occ.school_route.stops.flat_map { |s| s.riders.map(&:rid) }
      away = absences.fetch([ occ.school_route.plan.school_id, occ.date ], []).count { |a| rids.include?(a.rid) && a.covers?(session) }
      rids.size - away
    end

    def absences
      @absences ||= begin
        routes = @runs.select(&:school_route)
        routes.empty? ? {} : SchoolRiderAbsence.where(school_id: routes.map { it.school_route.plan.school_id }.uniq, date: routes.map(&:date).uniq)
                                               .group_by { [ it.school_id, it.date ] }
      end
    end

    # Marked completed by the office (V7-A3): who and when.
    def office_done(occ)
      { by: occ.ended_by&.name, at: occ.ended_at } if occ.office_done?
    end

    # How the driver ended the run: completed, forced (Force End Trip) or skipped (Skip Trip, maybe before the start).
    def driver_end(occ)
      return unless occ.driver_end

      { kind: occ.driver_end, at: occ.driver_end == "skipped" ? occ.cancelled_at : occ.ended_at, reason: occ.driver_end_reason,
        on_board: occ.end_on_board }
    end

    def replaced_by(occ)
      name = occ.driver&.name || occ.operator_driver&.name || occ.driver_name
      { driver_name: name, vehicle_plate: occ.original_vehicle_id ? occ.vehicle&.plate : nil }
    end
  end
end
