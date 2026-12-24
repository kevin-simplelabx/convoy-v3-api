# Driving a run in the Convoy Driver app, in the app's own words:
#   start       Swipe to start (On the Way): from 60 minutes before the start to 120 after (then trip_missed, by the phone's time), one trip on the road at a time; earlier only with
#               early: true (Start Trip Early, not for disposals: no approval, Ops Control shows an Info alert); the run records
#               early_min / late_min against Point 1's planned time
#   arrive      at a point (by hand or after the geofence countdown)
#   leave       a point: attendance or the count first when the route asks for it (force = leave anyway, recorded as left
#               early with the children still missing); passengers on the bus after it
#   skip_stop   a point (a reason; auto = nobody riding today)
#   attendance  tick children Boarded / Not Boarded / Alighted (QR scan or by hand)
#   count       boarded and alighted at the current point (runs without names)
#   route       Edit Route: the points skipped today and the children not boarding (the whole set each time)
#   complete    at the last point: everyone on board alights, optional feedback, the run ends; on_contractor_app: the
#               driver drove it in the main contractor's app (stops and counts recorded there), the run ends as it is
#   force_end   end where it is (a reason, after calling operations): the rest is not reached, who is on board is recorded
#   skip        skip the whole trip (a reason); allowed with passengers on board: before leaving Point 1, or later only when someone
#               is on board, who are then recorded as got off at the point the bus is at (their mark "Trip skipped"); the
#               number is end_on_board
#   leg_arrive / leg_leave / leg_skip { leg }  a leg of its own before Point 1 or after the last point (V8-R1,
#               Occurrences::Legs; leg = standby | attendant_pickup | attendant_dropoff): Arrive, Leave (Go to the next
#               place), Skip (only before arriving; also counts as left). Legs before the stops go in the trip's order and
#               Point 1 can't be arrived at while one is open; a leg after the stops needs the last point reached. At the
#               first pick-up point there is no standby step: the arrival at Point 1 is the report (Occurrences::Standby)
#   leg_board { boarded }  the bus attendant got on (true) or not (false), at the pick-up or at Point 1; can change
#               until the bus leaves Point 1. Not on board: no drop-off
#   standby_arrive / standby_leave / standby_skip  the same as leg_* with leg standby (the app's older buttons)
#   app_choice  after Start, on a run whose main contractor requires its own app: stay on Convoy Driver App or continue on
#               the contractor's app (can change until the run ends)
#   disposal_*  a disposal's start, runs, extensions and end (DisposalActions)
# start and disposal_start put the driver On Shift (Shift) and take gps_off: true when the driver chose Continue Without GPS
# (the run keeps the first time; Ops Control raises "Started without GPS").
# Each action carries client_id (uuid, from the app) and at (when it happened on the phone): the same client_id again
# does nothing (offline retries). Only this service writes driving data on a run.
module DriverApp
  class Drive < ApplicationService
    include DisposalActions

    ACTIONS = DriverAppAction::KINDS
    FORCE_END_REASONS = [ "Vehicle breakdown", "Accident", "Road closed", "Medical emergency", "Instructed by operations", "Other" ].freeze
    SKIP_TRIP_REASONS = [ "Traffic Congestion", "Permission granted by Supervisor/Manager" ].freeze
    APP_CHOICES = %w[stay contractor].freeze
    SKIP_STOP_REASONS = [ "No Passengers", "Passengers are late", "Traffic Congestion", "Instruction given by supervisor/client" ].freeze
    START_EARLY = 60.minutes
    # Actions that record arrivals at points: On Time (Trip History, Dashboard) is worked out again after them.
    TIMED = %w[arrive leave skip_stop route complete force_end disposal_start disposal_end].freeze
    UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

    def initialize(account:, member:, occ:, action:, params:)
      @account = account
      @member = member
      @occ = occ
      @action = action.to_s
      @params = params.to_h.deep_symbolize_keys
    end

    # The counts of a run worked out again from the children's records, for marks written outside the app (seeds).
    def self.recount(occ) = new(account: nil, member: nil, occ: occ.reload, action: "recount", params: {}).recount

    # [occurrence, replayed]
    def call
      raise Error.new("The app asked for something this trip cannot do (#{@action}). Update the app and try again", field_code: "not_in_list", field: :action) unless ACTIONS.include?(@action)

      client_id = @params[:client_id].to_s.downcase
      raise Error.new("The app did not send a valid action id. Close the app, open it again and try again", code: "invalid", field: :client_id, details: { client_id: [ "must be a UUID" ] }) unless client_id.match?(UUID)
      return [ @occ, true ] if DriverAppAction.exists?(driver_account_id: @account.id, client_id:)

      TripOccurrence.transaction do
        @occ.lock!
        @at = at
        check_run!
        public_send(@action)
        TripHistory::Punctuality.call(@occ) if TIMED.include?(@action)
        DriverAppAction.create!(company_id: @occ.company_id, driver_account: @account, client_id:, occurrence: @occ, kind: @action, at: @at,
                                payload:)
      end
      [ @occ, false ]
    end

    def start
      raise Error.new("This trip has started", code: "started") if @occ.started_at
      missed! if @at > @occ.start_closes_at
      opens = Runs.start_opens_at(@occ, points:)
      early = @at < opens
      if early && @occ.kind == "disposal" && early_flag?
        raise Error.new("A disposal starts from its own Start sheet", code: "early_not_offered")
      end
      if early && !early_flag?
        raise Error.new("You can start this trip from #{opens.in_time_zone.strftime('%H:%M')}", code: "too_early")
      end
      busy = Runs.on_the_road(@member, on: @occ.date)
      busy = nil if busy&.id == @occ.id
      raise Error.new("Finish the trip you are on first", code: "busy", details: { run_id: busy.id }) if busy

      Occurrences::DriverProgress.call(@occ, :start, at: @at, by: @account)
      @occ.update_columns(driver_seen_at: @occ.driver_seen_at || @at) # rubocop:disable Rails/SkipsModelValidations
      went_on_shift("trip_start")
    end

    def arrive
      point = point!
      raise Error.new("#{point[:name]} is a waypoint, not a stop. Drive through it", code: "waypoint", field: :position) if point[:waypoint]
      if point[:position] == first_point&.dig(:position) && (open = Occurrences::Legs.open_before(@occ, legs))
        raise Error.new("Go to Point 1 from the standby area first, or skip it", code: "standby_open") if open.kind == "standby"

        raise Error.new("Finish #{Occurrences::Legs.word(open.kind)} first, or skip it", code: "leg_open")
      end

      event = event_for(point)
      event.update!(arrived_at: event.arrived_at || @at, skipped: false, skip_reason: nil, skipped_by: nil, skipped_at: nil, source: "driver_app")
    end

    def leave
      point = point!
      event = event_for(point)
      raise Error.new("Arrive at #{point[:name]} first", code: "not_arrived") unless event.arrived_at
      raise Error.new("Start the disposal with the odometer", code: "disposal_not_started") if @occ.kind == "disposal" && @occ.disposal.nil?

      missing = missing_at(point)
      if missing.any? && !force?
        raise Error.new("Take attendance at #{point[:name]} first", code: "attendance_needed",
                        details: { missing: missing.size, names: missing.pluck(:name) })
      end
      boarded, alighted = counts_at(point, event)
      if Runs.requires(@occ) == "count" && boarded.nil? && alighted.nil? && !force?
        raise Error.new("Count the passengers at #{point[:name]} first", code: "count_needed")
      end

      event.update!(departed_at: @at, boarded:, alighted:, on_board: on_board_after(point, boarded, alighted),
                    left_early_missing: missing.any? ? missing.size : nil, source: "driver_app")
      left_last_point if point[:position] == last_point&.dig(:position)
    end

    def skip_stop
      point = point!
      reason = @params[:reason].to_s.squish.presence || (@params[:auto] ? "No one boarding today" : nil)
      raise Error.new("Pick a reason for skipping #{point[:name]}", field_code: "required", field: :reason, details: { reason: [ "can't be blank" ] }) unless reason

      event = event_for(point)
      raise Error.new("#{point[:name]} was already reached, so it cannot be skipped now", code: "already_reached", field: :position) if event.departed_at

      by = @params[:auto] ? "auto" : "driver"
      # The app skips a point it passes with nobody to board (auto): one skipped in Edit Route keeps that reason.
      reason, by = event.skip_reason, event.skipped_by if @params[:auto] && event.planned_skip
      event.update!(skipped: true, skip_reason: reason, skipped_by: by, skipped_at: @at, on_board: on_board_after(point, 0, 0), source: "driver_app")
    end

    def attendance
      marks = Array(@params[:marks]).map do |m|
        { key: m[:id], state: m[:state], method: m[:method], how: m[:how], lat: m[:lat], lng: m[:lng], at: @at, position: mark_position(m) }
      end
      raise Error.new("Mark at least one child, then save", field_code: "required", field: :marks) if marks.empty?

      Occurrences::MarkPassengers.call(occ: @occ, marks:, by: driver_name, source: "driver_app", by_role: @params[:marked_by_role])
      recount
    end

    # The point of a tick: the mark's own position (a correction from All Passengers), the call's, else the point the bus is at.
    def mark_position(mark)
      given = mark[:position].presence || @params[:position].presence
      return current_point&.dig(:position) unless given

      found = points.find { it[:position] == given.to_i }
      found&.dig(:position) || raise(Error.new("Point #{given} is not on this trip. Pick one of its stops", field: :position, code: "not_in_list", details: { position: [ "is not a point of this trip" ] }))
    end

    # The point the bus is at: arrived, not left yet.
    def current_point
      open = @occ.stop_events.find { it.arrived_at && !it.departed_at && !it.skipped }
      open && points.find { it[:position] == open.position }
    end

    # Names runs: every number comes from the children's records (never added up as you go): boarded and alighted at each point
    # the bus has left, and the passengers on the bus after it. A tick saved again or corrected later changes them all.
    def recount
      return unless Runs.requires(@occ) == "attendance"

      @passengers = nil
      running = 0
      points.reject { it[:waypoint] }.each do |point|
        event = @occ.stop_events.find { it.position == point[:position] }
        next unless event&.departed_at || event&.skipped

        if event.departed_at
          boarded, alighted = counts_at(point, event)
          running = [ running + boarded - alighted, 0 ].max
          event.update!(boarded:, alighted:, on_board: running)
        else event.update!(on_board: running)
        end
      end
    end

    def count
      point = point!
      boarded = count_param(:boarded)
      alighted = count_param(:alighted)
      event = event_for(point)
      event.update!(boarded:, alighted:, source: "driver_app")
    end

    # Edit Route: params skip (positions) and not_boarding (children), each the whole set.
    def route
      raise Error, "This trip has ended" if @occ.ended_at

      points = self.points
      skip = Array(@params[:skip]).map(&:to_i)
      bad = skip - points.reject { it[:waypoint] }.map { it[:position] }
      raise Error.new("Point #{bad.first} is not a stop of this trip, so it cannot be skipped", field_code: "not_in_list", field: :skip) if bad.any?

      @occ.stop_events.select(&:planned_skip).each do |e|
        e.update!(planned_skip: false, skipped: false, skip_reason: nil, skipped_by: nil, skipped_at: nil) unless skip.include?(e.position) || e.departed_at
      end
      points.select { skip.include?(it[:position]) }.each do |p|
        e = event_for(p)
        next if e.arrived_at

        e.update!(planned_skip: true, skipped: true, skip_reason: "Skipped by the driver before the trip", skipped_by: "plan", source: "driver_app")
      end

      wanted = Array(@params[:not_boarding]).map(&:to_s)
      now = @occ.passenger_marks.select { it.state == "not_boarding" }.map(&:passenger_key)
      marks = (wanted - now).map { { key: it, state: "not_boarding", at: @at } } + (now - wanted).map { { key: it, state: "expected" } }
      Occurrences::MarkPassengers.call(occ: @occ, marks:, by: driver_name, source: "driver_app") if marks.any?
    end

    def complete
      started!
      return complete_on_contractor_app if ActiveModel::Type::Boolean.new.cast(@params[:on_contractor_app])

      raise Error.new("End the disposal with the odometer", code: "disposal_end_needed") if @occ.kind == "disposal"
      last = points.reject { it[:waypoint] }.last
      event = event_for(last)
      on_board = on_board_before(last)
      on_names = @occ.passenger_marks.select { it.state == "boarded" }
      if on_names.any?
        marks = on_names.map { { key: it.passenger_key, state: "alighted", at: @at, position: last[:position] } }
        Occurrences::MarkPassengers.call(occ: @occ, marks:, by: driver_name, source: "driver_app")
      end
      event.update!(arrived_at: event.arrived_at || @at, departed_at: event.departed_at || @at, skipped: false, skipped_at: nil,
                    alighted: event.alighted || on_board, on_board: 0, source: "driver_app")
      left_last_point
      recount
      feedback(@params[:feedback])
      Occurrences::DriverProgress.call(@occ, :end, at: @at)
      @occ.update_columns(driver_end: "completed", end_on_board: 0) # rubocop:disable Rails/SkipsModelValidations
    end

    def force_end
      started!
      reason = @params[:reason].to_s
      raise Error.new("Pick why the trip ends here", field_code: "not_in_list", field: :reason, details: { reason: [ "is not on the list" ] }) unless FORCE_END_REASONS.include?(reason)
      raise Error.new("Call operations first, then confirm that you did", code: "call_operations", field: :called_operations) unless ActiveModel::Type::Boolean.new.cast(@params[:called_operations])

      on_board = current_on_board
      points.reject { it[:waypoint] }.each do |p|
        e = event_for(p)
        next if e.departed_at || e.skipped

        if e.arrived_at then e.update!(departed_at: @at, on_board:, source: "driver_app")
        else e.update!(skipped: true, skip_reason: "Trip force ended", skipped_by: "driver", skipped_at: @at, on_board:, source: "driver_app")
        end
      end
      close_disposal
      feedback(@params[:feedback] || "Force ended: #{reason}")
      from = @occ.status
      @occ.driver_force_end # the lifecycle allows it (AASM::InvalidTransition otherwise); update_columns stores it
      @occ.update_columns(ended_at: @at, status: @occ.status, completed_via: "force_end", overridden_fields: @occ.overridden_fields | [ "status" ], # rubocop:disable Rails/SkipsModelValidations
                          driver_end: "forced", driver_end_reason: reason, end_on_board: on_board, updated_at: Time.current, **next_version)
      Occurrences::StatusLog.add(@occ, event: :driver_force_end, from:, source: "driver", by: @account, at: @at, note: reason)
      Companies::Activate.call(@occ.company_id, at: @at)
    end

    def skip
      reason = @params[:reason].to_s
      raise Error.new("Pick a reason from the list for skipping this trip", field_code: "not_in_list", field: :reason, details: { reason: [ "is not on the list" ] }) unless SKIP_TRIP_REASONS.include?(reason)
      missed! if @occ.started_at.nil? && @at > @occ.start_closes_at
      on_board = on_board_now
      raise Error.new("This trip has started. Use Force End Trip", code: "started") if @occ.stop_events.any?(&:departed_at) && on_board.zero?

      drop_on_board(on_board)
      from = @occ.status
      @occ.driver_skip # the lifecycle allows it (AASM::InvalidTransition otherwise); update_columns stores it
      @occ.update_columns(end_on_board: on_board, status: @occ.status, cancelled_at: @at, cancelled_by_client: false, # rubocop:disable Rails/SkipsModelValidations
                          overridden_fields: @occ.overridden_fields | [ "status" ], ended_at: @occ.started_at && @at,
                          driver_end: "skipped", driver_end_reason: reason, updated_at: Time.current, **next_version)
      Occurrences::StatusLog.add(@occ, event: :driver_skip, from:, source: "driver", by: @account, at: @at, note: reason)
    end

    # Everyone on the bus gets off where it is (the point it is at, else the next one): named runs get each child's mark
    # (how: trip_skipped), counting runs the point's drop-off count.
    def drop_on_board(on_board)
      return if on_board.zero?

      point = current_point || points.reject { it[:waypoint] }.find { |p| e = event_for(p); !e.departed_at && !e.skipped }
      point ||= points.reject { it[:waypoint] }.last
      event = event_for(point)
      names = @occ.passenger_marks.select { it.state == "boarded" }
      if names.any?
        marks = names.map { { key: it.passenger_key, state: "alighted", at: @at, position: point[:position], how: "trip_skipped" } }
        Occurrences::MarkPassengers.call(occ: @occ, marks:, by: driver_name, source: "driver_app", by_role: @params[:marked_by_role])
      end
      event.update!(arrived_at: event.arrived_at || @at, departed_at: event.departed_at || @at, skipped: false, skipped_at: nil, on_board: 0,
                    alighted: names.any? ? event.alighted : event.alighted.to_i + on_board, source: "driver_app")
      recount
    end

    # Passengers on the bus now: the children marked boarded (named runs), else the count after the last point left.
    def on_board_now
      return @occ.passenger_marks.count { it.state == "boarded" } if Runs.requires(@occ) == "attendance"

      current_on_board
    end

    def leg_arrive
      leg = leg_step!
      raise Error.new("You have left #{leg_word(leg)}", code: leg_code(leg, "left")) if leg.event&.left_at

      write_leg(leg, arrived_at: leg.event&.arrived_at || @at)
    end

    def leg_leave
      leg = leg_step!
      raise Error.new("Arrive at #{leg_word(leg)} first", code: leg_code(leg, "not_arrived")) unless leg.event&.arrived_at

      write_leg(leg, left_at: leg.event.left_at || @at)
    end

    def leg_skip
      leg = leg_step!
      if leg.event&.arrived_at
        message = leg.kind == "standby" ? "You are at the standby area. Go to Point 1 instead" : "You are at #{leg_word(leg)}. Leave it instead"
        raise Error.new(message, code: leg_code(leg, "arrived"))
      end
      raise Error.new("You have left #{leg_word(leg)}", code: leg_code(leg, "left")) if leg.event&.left_at

      write_leg(leg, skipped_at: @at, left_at: @at)
    end

    # The bus attendant on board or not: at the pick-up (a place of its own) or at Point 1 (at stop).
    def leg_board
      started!
      leg = legs[:before].find { it.kind == "attendant_pickup" } or raise Error.new("This trip has no bus attendant to pick up", code: "no_leg")
      boarded = ActiveModel::Type::Boolean.new.cast(@params[:boarded])
      if boarded.nil?
        raise Error.new("Say whether the bus attendant is on board", field_code: "required", field: :boarded, details: { boarded: [ "can't be blank" ] })
      end
      if (e = first_point && @occ.stop_events.find { it.position == first_point[:position] }) && e.departed_at
        raise Error.new("The bus has left Point 1, so this can no longer change", code: "board_closed")
      end

      write_leg(leg, boarded:, boarded_at: @at) # No: the office bell's "Left without the bus attendant" (TripNotifications)
    end

    def standby_arrive = leg_arrive
    def standby_leave = leg_leave
    def standby_skip = leg_skip

    def app_choice
      contractor = Runs.contractor(@occ)
      raise Error.new("This trip does not use the main contractor's app", code: "not_required") unless contractor&.dig(:requires_app)

      started!
      choice = @params[:choice].to_s
      raise Error.new("Pick Stay or Continue on the contractor's app", field_code: "not_in_list", field: :choice, details: { choice: [ "is not on the list" ] }) unless APP_CHOICES.include?(choice)

      @occ.update_columns(contractor_app_choice: choice, contractor_app_chosen_at: @at, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      Realtime.runs_changed([ @occ ])
    end

    private

    # Starting a trip puts the driver On Shift; Continue Without GPS marks the run (the first time is kept).
    def went_on_shift(source)
      Shift.set(account: @account, on: true, at: @at, source:, company: @occ.company, occurrence: @occ)
      return unless ActiveModel::Type::Boolean.new.cast(@params[:gps_off])

      @occ.update_columns(gps_off_at: @occ.gps_off_at || @at) # rubocop:disable Rails/SkipsModelValidations
    end

    # Force End Trip on a disposal that has started: the block stops now, as at End Disposal but with no odometer, photo
    # or release (km stays null). A disposal not started yet has no block to close.
    def close_disposal
      disposal = @occ.disposal
      return if disposal.nil? || disposal.ended?

      disposal.runs.select(&:open?).each { it.update!(ended_at: @at) }
      disposal.ended_at = @at
      figures = disposal.figures(@at)
      disposal.update!(used_minutes: figures[:used_minutes], overtime_minutes: figures[:overtime_minutes])
    end

    # "I have completed my trip on {app}": no point is recorded here, who was on board is not known.
    def complete_on_contractor_app
      name = Runs.contractor(@occ)&.dig(:name)
      unless @occ.contractor_app_choice == "contractor"
        raise Error.new("Choose Continue on #{name || "the main contractor's app"} first", code: "choose_contractor_first")
      end

      feedback(@params[:feedback].presence || "Completed on #{name}. Stops and counts recorded there.")
      Occurrences::DriverProgress.call(@occ, :end, at: @at)
      @occ.update_columns(driver_end: "completed") # rubocop:disable Rails/SkipsModelValidations
    end

    # A new status is a real change: an office drawer opened before it gets 409 on its next action. The row is held by
    # lock! (call), so its lock_version is current.
    def next_version = { lock_version: @occ.lock_version + 1 }

    # What was sent, for the log: files as their names.
    def payload
      @params.except(:client_id).deep_transform_values { it.respond_to?(:original_filename) ? "file:#{it.original_filename}" : it }
    end

    def at
      given = @params[:at].presence && Time.zone.iso8601(@params[:at].to_s)
      [ given || Time.current, Time.current ].min
    rescue ArgumentError
      raise Error.new("The time the app sent is not valid. Update the app and try again", code: "invalid", field: :at, details: { at: [ "is not a time" ] })
    end

    def check_run!
      raise Error.new("This trip was given to another driver", code: "replaced") unless Runs.mine?(@occ, @member)
      raise Error.new("This trip was cancelled", code: "cancelled") if @occ.cancelled?
      # Missed by the server's clock, but the phone's time counts: a start (or skip) made in time while offline still goes through.
      missed! if @occ.missed? && (%w[start skip].exclude?(@action) || @at > @occ.start_closes_at)
      raise Error.new("This trip has ended", code: "ended") if (@occ.ended_at && @action != "attendance") || Runs.not_driven?(@occ)
    end

    def missed!
      raise Error.new("This trip can no longer be started here. If it was driven, tell your office", code: "trip_missed",
                      details: { start_closed_at: @occ.start_closes_at })
    end

    def started!
      raise Error.new("Swipe to start the trip first", code: "not_started") unless @occ.started_at
    end

    def force? = ActiveModel::Type::Boolean.new.cast(@params[:force])

    # Start Trip Early: the driver chose to start before the swipe window (no approval; the office is alerted by Ops Control).
    def early_flag? = ActiveModel::Type::Boolean.new.cast(@params[:early])

    def legs = @legs ||= Occurrences::Legs.for(@occ, points:)

    def first_point = points.find { !it[:waypoint] }

    # The leg asked for (standby_* actions: the standby). It needs Start and a drive of its own on this run (not a
    # disposal); a leg before the stops: Point 1 not reached and the legs before it done; after: the last point reached.
    def leg_step!
      started!
      kind = @action.start_with?("standby_") ? "standby" : @params[:leg].to_s
      unless OccurrenceLegEvent::KINDS.include?(kind)
        raise Error.new("Say which leg: standby, attendant_pickup or attendant_dropoff", field_code: "not_in_list", field: :leg, details: { leg: [ "is not on the list" ] })
      end
      all = legs[:before] + legs[:after]
      leg = all.find { it.kind == kind && it.drive }
      unless leg
        raise Error.new("This trip has no standby area to record", code: "no_standby") if kind == "standby"

        raise Error.new("This trip has no #{Occurrences::Legs.word(kind).delete_prefix('the ')} to record", code: "no_leg")
      end
      leg.before? ? before_leg_open!(leg) : after_leg_open!(leg)
      leg
    end

    def before_leg_open!(leg)
      e = @occ.stop_events.find { it.position == first_point&.dig(:position) }
      raise Error.new("You have arrived at Point 1", code: leg_code(leg, "done")) if e&.arrived_at

      earlier = legs[:before].take_while { it != leg }.find { it.drive && !it.done? }
      raise Error.new("Finish #{leg_word(earlier)} first, or skip it", code: "leg_order") if earlier
    end

    # After the stops: Go to Attendant Drop-Off once the bus left the last point (leg_arrive / leg_leave); They Got Off
    # Here (leg_skip) from the arrival at the last point.
    def after_leg_open!(_leg)
      e = last_point && @occ.stop_events.find { it.position == last_point[:position] }
      if @action == "leg_skip"
        raise Error.new("Arrive at the last point first", code: "leg_too_soon") unless e&.arrived_at || e&.skipped
      elsif !(e&.departed_at || e&.skipped)
        raise Error.new("Leave the last point first", code: "leg_too_soon")
      end
    end

    def last_point = points.reject { it[:waypoint] }.last

    # Q17: the client's trip ends here (Portal, Convoy App); the driver's run stays open until Complete Trip.
    def left_last_point
      @occ.update_columns(last_point_left_at: @occ.last_point_left_at || @at) # rubocop:disable Rails/SkipsModelValidations
    end

    def leg_word(leg) = Occurrences::Legs.word(leg.kind)
    # The standby keeps its own error codes (standby_left…); the other legs use leg_left….
    def leg_code(leg, what) = "#{leg.kind == 'standby' ? 'standby' : 'leg'}_#{what}"

    def write_leg(leg, **values)
      event = OccurrenceLegEvent.find_or_initialize_by(occurrence_id: @occ.id, occurrence_date: @occ.date, kind: leg.kind)
      event.update!(company_id: @occ.company_id, trip_leg: leg.record, **values)
      @occ.update_columns(updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      @occ.leg_events.reset
      @legs = nil
    end

    def points = @points ||= Occurrences::Stops.detailed(@occ)

    def point!
      started!
      position = @params[:position]
      found = position.present? && points.find { it[:position] == position.to_i }
      found || raise(Error.new("Point #{position} is not on this trip. Pick one of its stops", field_code: "not_in_list", field: :position, details: { position: [ "is not a point of this trip" ] }))
    end

    def event_for(point) = Runs.event_for(@occ, point)

    def passengers = @passengers ||= Occurrences::Passengers.call(@occ.tap { it.passenger_marks.reset }, points:)

    # Children who should get on or off here and are not ticked yet.
    def missing_at(point)
      return [] unless Runs.requires(@occ) == "attendance"

      passengers.select do |p|
        (p[:pickup_position] == point[:position] && p[:state] == "expected") ||
          (p[:dropoff_position] == point[:position] && p[:state] == "boarded" && !point[:school])
      end
    end

    # [boarded, alighted] at the point: the children recorded as boarded / alighted there (attendance runs; a child who got on
    # here still counts after alighting later), else what the app sent or counted before.
    def counts_at(point, event)
      if Runs.requires(@occ) == "attendance"
        [ passengers.count { it[:board_position] == point[:position] }, passengers.count { it[:alight_position] == point[:position] } ]
      else
        [ @params.key?(:boarded) ? count_param(:boarded) : event.boarded, @params.key?(:alighted) ? count_param(:alighted) : event.alighted ]
      end
    end

    def count_param(key)
      value = Integer(@params[key].presence || 0, exception: false)
      raise Error.new("#{key.to_s.humanize} must be 0 or more. Enter the number of passengers again", field_code: "out_of_range", field: key, details: { key => [ "must be 0 or more" ] }) if value.nil? || value.negative?

      value
    end

    # Passengers on the bus before reaching the point: what was left after the points before it.
    def on_board_before(point)
      before = points.take_while { it[:position] != point[:position] }.map { it[:position] }
      @occ.stop_events.select { before.include?(it.position) && it.on_board }.max_by { before.index(it.position) }&.on_board.to_i
    end

    def on_board_after(point, boarded, alighted)
      given = @params[:on_board].presence && Integer(@params[:on_board], exception: false)
      given || [ on_board_before(point) + boarded.to_i - alighted.to_i, 0 ].max
    end

    # Passengers on the bus now: after the last point recorded, in driving order.
    def current_on_board
      order = points.map { it[:position] }
      @occ.stop_events.select(&:on_board).max_by { |e| order.index(e.position) || -1 }&.on_board.to_i
    end

    def feedback(note)
      return if note.blank?

      report = @occ.driver_report || @occ.build_driver_report(company_id: @occ.company_id)
      report.update!(driver_name:, note: note.to_s.strip.truncate(2000), submitted_at: @at)
    end

    def driver_name = @account.name.presence || @member.name
  end
end
