# Attendance on a run with names (School Bus, School Run), from the Driver app or the Scheduler's Passenger List.
# marks: [{ key, state, method, how, lat, lng, at, position }]; how (scan | tick | not_boarded | all | correction) is how the
# app says the mark was made, worked out from method and state when missing; every change is also kept as an
# occurrence_passenger_events row (the TODAY list on the passenger card). state boarded | alighted | not_boarded | not_boarding, or expected to
# clear the mark. position = the point where it happened (board_position / alight_position, what the counts per point come
# from). A child must be on the run's list. Boarding keeps its first time and place; alighting boards too when not ticked.
# Ticking Boarded on a child who alighted undoes the alight; so does expected with the alight point (the app unticking it).
# A child newly boarded / alighted on a School Bus run is told to their Family in the Convoy App (ConvoyApp::Alerts::Attendance).
module Occurrences
  class MarkPassengers < ApplicationService
    STATES = (OccurrencePassenger::STATES + %w[expected]).freeze

    def initialize(occ:, marks:, by:, source:, by_role: nil)
      @occ = occ
      @marks = Array(marks).map { it.to_h.symbolize_keys }
      @by = by
      @source = source
      @by_role = by_role.presence_in(OccurrencePassengerEvent::ROLES) || (source == "office" ? "office" : "driver")
    end

    def call
      names = roster
      rows = @occ.passenger_marks.where(passenger_key: @marks.map { it[:key].to_s }).index_by(&:passenger_key)
      @changed = []
      @events = []
      OccurrencePassenger.transaction do
        @marks.each do |m|
          key = m[:key].to_s
          raise Error.new("#{key} is not on this trip. Reload the passenger list", code: "not_on_trip", details: { key: }) unless names.key?(key)
          raise Error.new("Mark each passenger Boarded, Alighted, Not Boarded, Not Boarding or Expected", field: :state) unless STATES.include?(m[:state].to_s)

          mark(rows[key] || @occ.passenger_marks.build(company_id: @occ.company_id, passenger_key: key), m, names[key])
        end
        OccurrencePassengerEvent.insert_all!(@events) if @events.any?
      end
      ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Attendance.call(occ: @occ, marks: @changed) } if @changed.any?
      @occ.passenger_marks.reset
    end

    private

    def mark(row, m, name)
      state = m[:state].to_s
      position = Integer(m[:position].presence, exception: false)
      at = m[:at] || Time.current
      return undo_alight(row, m, at) if state == "expected" && row.state == "alighted" && position && position == row.alight_position
      return clear(row, m, at) if state == "expected" && row.persisted?
      return if state == "expected"

      method = m[:method].presence || "tick"
      event(row, m, at, state, position) if row.state != state || row.new_record?
      @changed << [ row.passenger_key, state, state == "boarded" ? row.board_position || position : position ] if %w[boarded alighted].include?(state) && row.state != state
      row.assign_attributes(name:, state:, marked_by: @by, source: @source)
      case state
      when "boarded"
        row.assign_attributes(boarded_at: row.boarded_at || at, board_method: row.board_method || method, board_position: row.board_position || position,
                              alighted_at: nil, alight_method: nil, alight_position: nil)
        row.assign_attributes(board_lat: m[:lat], board_lng: m[:lng]) if m[:lat] && row.board_lat.nil?
      when "alighted"
        row.assign_attributes(boarded_at: row.boarded_at || at, board_method: row.board_method || method, alighted_at: at, alight_method: method,
                              alight_lat: m[:lat], alight_lng: m[:lng], alight_position: position)
      else
        row.assign_attributes(boarded_at: nil, board_method: nil, board_lat: nil, board_lng: nil, board_position: nil,
                              alighted_at: nil, alight_method: nil, alight_lat: nil, alight_lng: nil, alight_position: nil)
      end
      row.save!
    end

    def clear(row, m, at)
      event(row, m, at, "expected", nil) unless row.state == "not_boarding"
      row.destroy!
    end

    # Back to boarded: keeps where and when the child got on.
    def undo_alight(row, m, at)
      event(row, m, at, "boarded", row.board_position, how: "correction")
      @changed << [ row.passenger_key, "boarded", row.board_position ]
      row.update!(state: "boarded", alighted_at: nil, alight_method: nil, alight_lat: nil, alight_lng: nil, alight_position: nil)
    end

    KINDS = { "boarded" => "boarded", "alighted" => "alighted", "not_boarded" => "not_boarded", "expected" => "cleared" }.freeze

    # not_boarding (Edit Route, before the trip) is a plan, not a mark made on the run: no event.
    def event(row, m, at, state, position, how: nil)
      kind = KINDS[state] or return
      how ||= how_of(m, state)
      kind = "trip_skipped" if how == "trip_skipped"
      @events << { company_id: @occ.company_id, occurrence_id: @occ.id, occurrence_date: @occ.date, passenger_key: row.passenger_key,
                   kind:, at:, position:, how:, by_name: @by, by_role: @by_role, created_at: Time.current, updated_at: Time.current }
    end

    def how_of(m, state)
      given = m[:how].to_s
      return given if OccurrencePassengerEvent::HOWS.include?(given)
      return "office" if @source == "office"
      return "not_boarded" if state == "not_boarded"

      m[:method].to_s.in?(%w[qr card palm]) ? "scan" : "tick"
    end

    # key => name of every child on the run's list.
    def roster
      if @occ.school_route
        rids = @occ.school_route.stops.flat_map { |s| s.riders.map(&:rid) }
        info = SchoolRider.of_school_on(@occ.school_route.plan.school, @occ.date).where(rid: rids).pluck(:rid, :name).to_h
        rids.to_h { [ it, info[it] || it ] }
      elsif @occ.trip&.school_run?
        SchoolRuns::Passengers.call(@occ)[:stops].flat_map { |s| s[:students] }.to_h { [ it[:key], it[:name] ] }
      else {}
      end
    end
  end
end
