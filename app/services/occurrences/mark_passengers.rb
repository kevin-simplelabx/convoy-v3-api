# Attendance on a run with names (School Bus, School Run), from the Driver app or the Scheduler's Passenger List.
# marks: [{ key, state, method, lat, lng, at, position }]; state boarded | alighted | not_boarded | not_boarding, or expected to
# clear the mark. position = the point where it happened (board_position / alight_position, what the counts per point come
# from). A child must be on the run's list. Boarding keeps its first time and place; alighting boards too when not ticked.
# Ticking Boarded on a child who alighted undoes the alight; so does expected with the alight point (the app unticking it).
# A child newly boarded / alighted on a School Bus run is told to their Family in the Convoy App (ConvoyApp::Alerts::Attendance).
module Occurrences
  class MarkPassengers < ApplicationService
    STATES = (OccurrencePassenger::STATES + %w[expected]).freeze

    def initialize(occ:, marks:, by:, source:)
      @occ = occ
      @marks = Array(marks).map { it.to_h.symbolize_keys }
      @by = by
      @source = source
    end

    def call
      names = roster
      rows = @occ.passenger_marks.where(passenger_key: @marks.map { it[:key].to_s }).index_by(&:passenger_key)
      @changed = []
      OccurrencePassenger.transaction do
        @marks.each do |m|
          key = m[:key].to_s
          raise Error.new("#{key} is not on this trip", code: "not_on_trip", details: { key: }) unless names.key?(key)
          raise Error, "Mark boarded, alighted, not_boarded, not_boarding or expected" unless STATES.include?(m[:state].to_s)

          mark(rows[key] || @occ.passenger_marks.build(company_id: @occ.company_id, passenger_key: key), m, names[key])
        end
      end
      ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Attendance.call(occ: @occ, marks: @changed) } if @changed.any?
      @occ.passenger_marks.reset
    end

    private

    def mark(row, m, name)
      state = m[:state].to_s
      position = Integer(m[:position].presence, exception: false)
      return undo_alight(row) if state == "expected" && row.state == "alighted" && position && position == row.alight_position
      return row.destroy! if state == "expected" && row.persisted?
      return if state == "expected"

      at = m[:at] || Time.current
      method = m[:method].presence || "tick"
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

    # Back to boarded: keeps where and when the child got on.
    def undo_alight(row)
      @changed << [ row.passenger_key, "boarded", row.board_position ]
      row.update!(state: "boarded", alighted_at: nil, alight_method: nil, alight_lat: nil, alight_lng: nil, alight_position: nil)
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
