# A driver's runs in the Convoy Driver app: the company's runs (trip_occurrences, within the horizon) the membership
# drives, plus those a replacement took from them (shown as Replaced). Status and kind in the app's words
# (decided 26/10/2026): Scheduled, On the Way, Started, Ended, Skipped, Replaced, Cancelled.
module DriverApp
  module Runs
    # Not shown: removed by a change of plan, or a day the calendar skips.
    HIDDEN = %w[removed skipped].freeze
    KINDS = { "school_route" => "school", "school_run" => "school_run", "corporate_shuttle" => "shuttle", "disposal" => "disposal",
              "airport_transfer" => "airport", "ad_hoc" => "adhoc", "dry_run" => "dry_run" }.freeze
    KIND_LABELS = { "school" => "School Bus", "school_run" => "School Run", "shuttle" => "Shuttle", "disposal" => "Disposal",
                    "airport" => "Airport Transfer", "adhoc" => "Ad Hoc", "dry_run" => "Dry Run" }.freeze
    STATUS_LABELS = { "scheduled" => "Scheduled", "on_the_way" => "On the Way", "started" => "Started", "ended" => "Ended",
                      "replaced" => "Replaced", "skipped" => "Skipped", "cancelled" => "Cancelled" }.freeze
    INCLUDES = [ :client, :vehicle, :original_vehicle, :driver, :operator_driver, :stop_events, :replacement, { trip_run: :times }, { time_change: :changed_by },
                 { trip: [ :client, :partner_app, :dry_run, { stops: :photos }, :route_vias, :standby ] }, { school_route: [ { stops: [ :riders, :stop_point, { stop: :points } ] }, { plan: :school } ] } ].freeze

    DETAIL_INCLUDES = [ *INCLUDES, :passenger_marks, :driver_report, { disposal: %i[runs extensions] },
                        { trip: [ :client, :partner_app, :route_vias, :attachments, { dry_run: %i[photos stop_results] }, { stops: :photos }, { standby: :photos }, { booking_trip: { booking: :days } } ] },
                        { school_route: [ :attendant, { plan: { school: :client } } ] } ].freeze

    module_function

    def scope(member)
      own, was = member.is_a?(OperatorDriver) ? %i[operator_driver_id original_operator_driver_id] : %i[driver_id original_driver_id]
      TripOccurrence.where.not(status: HIDDEN).where(own => member.id).or(TripOccurrence.where.not(status: HIDDEN).where(was => member.id))
    end

    # The ids among [[id, date]] whose Trip Details (GET /driver/runs/:id) open for this membership now: the bell's
    # run.open. One query; the dates let PG prune the month partitions.
    def openable_ids(member, runs)
      return Set.new if runs.empty?

      scope(member).where(id: runs.map(&:first), date: runs.map(&:last).uniq).pluck(:id).to_set
    end

    # The run's standby for the driver (null: none, not needed on this run, the way back has none, or a disposal).
    # at_first_point: no standby leg, the arrival at Point 1 is the report (same, or the pin within 20 m of Point 1).
    # times: what the driver recorded at a separate standby (skipped also sets left_at).
    def standby(occ, points: nil)
      return if occ.kind == "disposal"

      info = Occurrences::Standby.for(occ, points:) or return
      { same: info.same, at_first_point: info.at_first_point, location: info.record.location, minutes: info.minutes,
        report_time: info.report_time, pickup_time: info.pickup_time,
        times: { arrived_at: occ.standby_arrived_at, left_at: occ.standby_left_at, skipped_at: occ.standby_skipped_at } }
    end

    # The run's record at a point (built when there is none yet).
    def event_for(occ, point)
      occ.stop_events.find { it.position == point[:position] } ||
        occ.stop_events.build(company_id: occ.company_id, position: point[:position], stop_name: point[:name], source: "driver_app")
    end

    # The run this driver has started and not ended (the trip on the road), or nil.
    def on_the_road(member, on: Date.current)
      scope(member).where(date: (on - 1)..on, ended_at: nil).where.not(started_at: nil).where.not(status: "cancelled")
                   .includes(INCLUDES).order(:started_at).to_a.reverse.find { mine?(it, member) }
    end

    # This Date Only (V5-A2): the amber Time changed chip and banner, on the changed date only (the shift is the run's own).
    # by: the office user (nil → "Your company"); no files in the app.
    def time_change(occ)
      return if occ.shift_minutes.zero?

      change = occ.time_change
      { from: Clock.hm(occ.start_time - occ.shift_minutes), to: occ.start_time_hm, note: change&.note, by: change&.changed_by&.name, at: change&.changed_at }
    end

    def mine?(occ, member) = (member.is_a?(OperatorDriver) ? occ.operator_driver_id : occ.driver_id) == member.id

    # OccurrenceCompleteJob completes every run past its end (OS pay, invoices, reports): one never started in the app
    # is over (ended, started_at null); one on the road stays drivable until the driver ends it (ended_at).
    def not_driven?(occ) = occ.completed? && occ.started_at.nil? && occ.ended_at.nil?

    def kind(occ) = KINDS.fetch(occ.kind, "adhoc")

    def status(occ, member)
      if occ.cancelled? then occ.driver_end == "skipped" ? "skipped" : "cancelled"
      elsif !mine?(occ, member) then "replaced"
      elsif occ.ended_at || not_driven?(occ) then "ended"
      elsif occ.started_at then occ.stop_events.any?(&:departed_at) ? "started" : "on_the_way"
      else "scheduled"
      end
    end

    # "To School", "Outbound", "Arrival"… — the line under the route name.
    def direction(occ)
      return occ.school_route.plan.session == "am" ? "To School" : "To Home" if occ.school_route

      trip = occ.trip
      case trip.kind
      when "school_run" then trip.session == "pm" ? "To Home" : "To School"
      when "corporate_shuttle" then occ.trip_run&.direction == 2 ? "Return" : "Outbound"
      when "airport_transfer" then trip.airport_direction&.humanize
      when "disposal" then "As Directed"
      else trip.is_return? ? "Return" : "One Way"
      end
    end

    # The client as the driver sees it: the customer served, "via" the main contractor on a sub-contracted trip.
    # A sub-contracted trip: the main contractor (its name is also the name of its own driver app). requires_app: the trip
    # form's Require Main Contractor App; choice: what the driver picked after Start (stay / contractor, API-ISSUES #16).
    def contractor(occ)
      return unless occ.trip&.subcontracted?

      { name: occ.client&.name, app_name: occ.client&.name, requires_app: occ.trip.require_contractor_app, choice: occ.contractor_app_choice,
        chosen_at: occ.contractor_app_chosen_at }
    end

    # The app the driver opens for a run the main contractor wants in its own app: { name, android_package, ios_app_id,
    # ios_url_scheme } (open it if installed, else the store page), or nil.
    def partner_app(occ)
      trip = occ.trip
      return unless trip&.require_contractor_app
      if trip.own_contractor_app?
        { name: trip.contractor_app_name, android_package: trip.contractor_app_android, ios_app_id: trip.contractor_app_ios, ios_url_scheme: nil }
      else
        trip.partner_app&.slice(:name, :android_package, :ios_app_id, :ios_url_scheme)&.symbolize_keys
      end
    end

    def contractor_app?(occ) = !!contractor(occ)&.dig(:requires_app)

    def client(occ)
      return { name: occ.school_route.plan.school.name, via: nil } if occ.school_route

      trip = occ.trip
      if trip.subcontracted? && trip.service_for.present? then { name: trip.service_for, via: occ.client&.name }
      else { name: occ.client&.name, via: nil }
      end
    end

    # Pay multiplier from Convoy OS: own drivers only, never on a disposal.
    def trip_value(occ, member) = member.is_a?(Driver) && occ.kind != "disposal" && mine?(occ, member) ? occ.trip_value : nil

    # Attendance (names) on School Bus and on a School Run with a name list; a head count on a School Run without one (an
    # excursion) and on a Corporate Shuttle that asks for it; nothing for ad hoc / charter, airport and disposal.
    def requires(occ)
      trip = occ.trip
      if occ.school_route then "attendance"
      elsif trip&.school_run? then SchoolRuns::Passengers.named?(occ) ? "attendance" : "count"
      elsif trip&.corporate_shuttle? && trip.head_count? then "count"
      end
    end
  end
end
