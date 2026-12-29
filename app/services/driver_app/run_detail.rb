# Trip Details in the Driver app: the run card plus everything the driver reads before and during the trip — trip
# value, notes, airport and disposal blocks, Day n of N, standby, attachments, Point of Contact (the main contractor's
# app is on the card), the replacement, the points (map and stop list with what was recorded), the names and Before You Go.
module DriverApp
  class RunDetail < ApplicationService
    def initialize(member:, occ:)
      @member = member
      @occ = occ
      @trip = occ.trip
      @marks = ChangeMarks.new(member)
    end

    def call
      points = Occurrences::Stops.detailed(@occ)
      passengers = Occurrences::Passengers.call(@occ, points:)
      RunList.new(member: @member, runs: [ @occ ], marks: @marks).card(@occ).merge(
        route_change: route_change(passengers),
        trip_value: Runs.trip_value(@occ, @member), notes: @trip&.notes, airport:, disposal:, series:, standby: standby(points),
        **Runs.legs(@occ, points:, detail: true).then { { legs_before: it[:before], legs_after: it[:after] } }, attachments:,
        contacts:, replacement:, driver_feedback:, dry_run_stops: DryRun.results(@occ), points: with_record(points, passengers), passengers:,
        before_you_go: { not_riding: not_riding(passengers, points), skipped_points: skipped_points(points) },
        expected_pax: passengers.any? ? passengers.count { !it[:state].in?(%w[bus_not_required not_boarding]) } : @occ.pax
      )
    end

    private

    # What Changed (V9-D1); a new student's note is the one on their line in passengers.
    def route_change(passengers)
      change = @marks.details(@occ) or return
      notes = passengers.to_h { [ it[:id], it[:note].presence ] }
      change.merge(joins: change[:joins].map { it.merge(note: notes[it[:passenger_id]]) })
    end

    NO_MARK = { was_at: nil, was: nil, is_new: false }.freeze

    def with_record(points, passengers)
      events = @occ.stop_events.index_by(&:position)
      marks = @marks.marks(@occ)
      points.each_with_index.map do |p, i|
        e = events[p[:position]]
        p.slice(:position, :name, :address, :lat, :lng, :planned_time, :note, :pickup, :dropoff, :waypoint, :school, :photos,
                :street_view_url, :vias).merge(
          number: i + 1, lat: p[:lat]&.to_f, lng: p[:lng]&.to_f,
          pickups: passengers.count { it[:pickup_position] == p[:position] }, dropoffs: passengers.count { it[:dropoff_position] == p[:position] },
          **marks.fetch(p[:position], NO_MARK), record: e && record(e, p)
        )
      end
    end

    # What was recorded at a point; on_board = passengers on the bus after it, left_early = left with children not boarded
    # before the wait was over (until = planned time + the company's pick-up grace).
    def record(e, point)
      left_early = e.left_early_missing &&
                   { missing: e.left_early_missing, until: point[:planned_minute] && Clock.hm(point[:planned_minute] + @occ.company.pickup_grace_minutes) }
      { arrived_at: e.arrived_at, departed_at: e.departed_at, skipped: e.skipped, skipped_at: e.skipped_at, skip_reason: e.skip_reason,
        boarded: e.boarded, alighted: e.alighted, on_board: e.on_board, left_early: }
    end

    # The note the driver left when ending the trip (Complete, Force End, End Disposal).
    def driver_feedback
      r = @occ.driver_report or return nil
      { note: r.note, at: r.submitted_at }
    end

    # Points skipped today in Edit Route.
    def skipped_points(points)
      planned = @occ.stop_events.select(&:planned_skip).map(&:position)
      points.select { planned.include?(it[:position]) }.map { { position: it[:position], name: it[:name] } }
    end

    # Children not riding today, at their own stop (the pick-up in the morning, the drop-off in the afternoon): position
    # is that point's (points[].position).
    def not_riding(passengers, points)
      names = points.to_h { [ it[:position], it[:name] ] }
      school = (points.find { it[:school] } || (@trip&.heading_home? ? points.first : points.last))&.dig(:position)
      passengers.select { it[:state].in?(%w[bus_not_required not_boarding]) }.map do |p|
        at = p[:pickup_position] == school ? p[:dropoff_position] : p[:pickup_position]
        { id: p[:id], name: p[:name], position: at, point: names[at], state: p[:state], reason: p[:reason] }
      end
    end

    def airport
      return unless @trip&.airport_transfer?

      { direction: @trip.airport_direction, flight_number: @trip.flight_number, flight_time: @trip.flight_time_hm, flight_city: @trip.flight_city,
        terminal: @trip.terminal, wait_minutes: @trip.wait_minutes, meet_and_greet: @trip.meet_and_greet, signboard_name: @trip.signboard_name,
        luggage: @trip.luggage_on ? %i[cabin medium large extra_large oversized].to_h { [ it, @trip.public_send(:"luggage_#{it}") ] } : nil }
    end

    # The booked block and, once started, what the Driver app recorded with the block clock. Before the start, the
    # odometer the bus last ended a disposal on (Day n+1 of a multi-day booking starts from Day n's reading).
    def disposal
      return unless @trip&.disposal?

      d = @occ.disposal
      { hours: @trip.hours&.to_f, record: d && DriverDisposalBlueprint.render_as_hash(d.decorate),
        suggested_start_odometer: d ? nil : last_odometer }
    end

    def last_odometer
      return unless @occ.vehicle_id

      OccurrenceDisposal.joins("JOIN trip_occurrences o ON o.id = occurrence_disposals.occurrence_id AND o.date = occurrence_disposals.occurrence_date")
                        .where(o: { vehicle_id: @occ.vehicle_id }).where.not(end_odometer: nil).order(ended_at: :desc).pick(:end_odometer)
    end

    # Day n of N for a booking over several days (each day is its own trip).
    def series
      bt = @trip&.booking_trip or return nil
      days = bt.booking.days.sort_by(&:date)
      return nil if days.size < 2

      { day: days.index { it.id == bt.booking_day_id }.to_i + 1, of: days.size, title: bt.booking.number }
    end

    # The card's standby plus the place (address, S pin, note, Street View, photos; empty at the first pick-up point).
    def standby(points)
      base = Runs.standby(@occ, points:) or return nil
      s = @trip.standby
      base.merge(address: s.address, lat: s.lat&.to_f, lng: s.lng&.to_f, note: s.note, street_view_url: s.street_view_url,
                 photos: s.photos.map { it.decorate.photo_info })
    end

    def attachments = (@trip&.attachments || []).map { it.decorate.file_info(:file) }

    # Point of Contact: requestor, guest, the main contractor's contact; on a disposal the coordinator who directs the bus
    # (the booking's coordinator, else the requestor, who is then not listed twice); on School Bus the route's attendant
    # and the school's office (the school's client contact). Operations is on GET /driver/company.
    def contacts
      return school_contacts(@occ.school_route) if @occ.school_route
      return [] unless @trip

      attendant_contacts + trip_contacts
    end

    # V8-D4: the bus attendant first (the pick-up's, else the drop-off's; both when two people).
    def attendant_contacts
      legs = [ @trip.attendant_pickup, @trip.attendant_dropoff ].compact
      legs = [] if @trip.dry_run?
      legs.uniq { [ it.attendant_name, it.attendant_phone ] }.map do |leg|
        { role: "attendant", name: leg.attendant_name, phone: PhoneNormalizer.display(leg.attendant_phone),
          note: leg.is_a?(TripAttendantPickup) ? "Travels on the bus. Call first for anything about the children" : "Gets off with this bus" }
      end
    end

    def trip_contacts
      coordinator = coordinator_contact
      requestor = [ "requestor", @trip.requestor_name, @trip.requestor_phone ] if @trip.requestor_name.present?
      requestor = nil if coordinator && requestor && same_person?(coordinator, requestor)
      [ coordinator, requestor,
        ([ "guest", @trip.guest_name, @trip.guest_phone ] if @trip.guest_name.present? && !@trip.guest_is_requestor),
        ([ "main_contractor", @trip.contractor_contact_name, @trip.contractor_contact_phone ] if @trip.contractor_contact_name.present?) ]
        .compact.map { |role, name, phone, note| { role:, name:, phone: PhoneNormalizer.display(phone), note: } }
    end

    def coordinator_contact
      return unless @trip.disposal?

      b = @trip.booking_trip&.booking
      return [ "coordinator", b.coordinator_name, b.coordinator_phone, b.coordinator_org ] if b&.coordinator_name.present?

      [ "coordinator", @trip.requestor_name, @trip.requestor_phone, nil ] if @trip.requestor_name.present?
    end

    def same_person?(a, b) = a[1].squish.casecmp?(b[1].squish) && a[2].to_s.delete("^0-9") == b[2].to_s.delete("^0-9")

    def school_contacts(route)
      attendant = route.attendant unless route.attendant&.discarded?
      school = route.plan.school
      office = school.client if school.client&.phone.present?
      [ (attendant && { role: "attendant", name: attendant.name, phone: PhoneNormalizer.display(attendant.phone), note: attendant.notes.presence }),
        (office && { role: "school_office", name: office.contact_name.presence || school.name, phone: PhoneNormalizer.display(office.phone), note: nil }) ].compact
    end

    def replacement
      rep = @occ.replacement or return nil
      { kind: rep.kind, reason: rep.reason, driver_name: @occ.driver&.name || @occ.operator_driver&.name || @occ.driver_name,
        vehicle_plate: @occ.original_vehicle_id ? @occ.vehicle&.plate : nil, original_vehicle_plate: @occ.original_vehicle&.plate }
    end
  end
end
