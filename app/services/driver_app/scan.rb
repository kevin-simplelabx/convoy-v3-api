# Scan Boarding Pass (B10, V2 note driver-qr-scan-smart): the Driver app sends the text of a child's rotating pass
# (ConvoyApp::ChildLogin::Pass, "CVP1.<pass_id>.<step>.<code>") and the tab that is open; the server checks the pass and
# answers what the scan means. Nothing is saved here: the app ticks the child on the attendance sheet and Confirm saves it
# with the attendance action (method "qr"), as the HTML does. School Bus only (School Run has no passes).
#   mode board (Pick-up tab):  Already on board · Boarded · Boarded here. Usually gets on at Point N
#   mode alight (Drop-off tab): Already got off · Not on board (nothing to tick) · Got off · Got off here. Usually gets off at Point N
#   any: Not on this trip (not a pass, signed out, another child) · Old code (a genuine pass outside the time window)
# Answers what the server has saved; the app shows "Already…" itself for a child it ticked on the open sheet.
#   Scan.call(occ:, code:, mode:, position:) → { result, tone, text, passenger_id, name, set }
module DriverApp
  class Scan < ApplicationService
    MODES = %w[board alight].freeze
    TEXTS = {
      "not_on_trip" => [ "danger", "Not on this trip" ],
      "old_code" => [ "danger", "Old code. Ask the child to open the live pass in the Convoy app" ],
      "already_on_board" => [ "info", "Already on board" ],
      "boarded" => [ "success", "Boarded" ],
      "boarded_other_point" => [ "warning", "Boarded here. Usually gets on at %s" ],
      "already_got_off" => [ "info", "Already got off" ],
      "not_on_board" => [ "danger", "Not on board. Check with the bus crew before letting them go" ],
      "got_off" => [ "success", "Got off" ],
      "got_off_other_point" => [ "warning", "Got off here. Usually gets off at %s" ]
    }.freeze
    # What the sheet ticks for each answer (null = nothing).
    SETS = { "boarded" => "boarded", "boarded_other_point" => "boarded", "got_off" => "alighted", "got_off_other_point" => "alighted" }.freeze

    def initialize(occ:, code:, mode:, position: nil, now: Time.current)
      @occ = occ
      @code = code
      @mode = mode.to_s
      @position = position
      @now = now
    end

    def call
      raise Error.new("Only School Bus trips have boarding passes. This trip has none to scan", code: "no_passes") unless @occ.school_route
      raise Error.new("The app did not say whether the child boards or gets off. Update the app and try again", field_code: "not_in_list", field: :mode, details: { mode: [ "is not board or alight" ] }) unless MODES.include?(@mode)

      @points = Occurrences::Stops.detailed(@occ)
      here = point!
      check = ConvoyApp::ChildLogin::Pass.check(@code, at: @now)
      return answer("not_on_trip") if check.state == "invalid"
      return answer("old_code") if check.state == "old"

      row = passenger(check.session.dependant_id) or return answer("not_on_trip")
      answer(@mode == "board" ? board(row, here) : alight(row, here), row)
    end

    private

    def board(row, here)
      return "already_on_board" if row[:state] == "boarded"
      return "already_got_off" if row[:state] == "alighted"

      row[:pickup_position] == here ? "boarded" : "boarded_other_point"
    end

    def alight(row, here)
      return "already_got_off" if row[:state] == "alighted"
      return "not_on_board" unless row[:state] == "boarded"

      row[:dropoff_position] == here ? "got_off" : "got_off_other_point"
    end

    # The point of the scan: the one sent, else the point the bus is at (arrived, not left yet).
    def point!
      if @position.present?
        found = @points.find { it[:position] == Integer(@position, exception: false) }
        return found[:position] if found

        raise Error.new("Point #{@position} is not on this trip. Pick one of its stops", field_code: "not_in_list", field: :position, details: { position: [ "is not a point of this trip" ] })
      end
      open = @occ.stop_events.find { it.arrived_at && !it.departed_at && !it.skipped }
      return open.position if open

      raise Error.new("Arrive at a stop first, then scan the pass", field_code: "required", field: :position, details: { position: [ "is missing" ] })
    end

    # The child's row on this run's list, through the Family rider of the pass's child at this run's school.
    def passenger(dependant_id)
      rid = FamilyRider.where(dependant_id:, school_id: @occ.school_route.plan.school_id).pick(:rid) or return nil
      Occurrences::Passengers.call(@occ, points: @points).find { it[:id] == rid }
    end

    def answer(result, row = nil)
      tone, text = TEXTS.fetch(result)
      usual = row && (result == "boarded_other_point" ? row[:pickup_position] : row[:dropoff_position])
      text = format(text, Occurrences::Passengers.point_label(@points, usual)) if text.include?("%s")
      { result:, tone:, text: row ? "#{row[:name]} | #{text}" : text, passenger_id: row&.dig(:id), name: row&.dig(:name), set: SETS[result] }
    end
  end
end
