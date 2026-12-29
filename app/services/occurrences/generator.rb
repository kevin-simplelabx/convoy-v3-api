# What a trip's occurrences should be between two dates (pure: no writes). One row per date the trip runs
# x shuttle run x vehicle slot (and a second part for a handover), with the layers of .notes/domains/occurrences.md (Layer model) applied in order:
#   1 the trip (times, vehicle slot, Vehicle for Each Run), 2 assignment, 3 hand changes kept on the stored row
#   (bus, operator cost, This Date Only shift), 4 replacement. Status (5) is Sync's.
# Sync writes these rows (up to the horizon).
module Occurrences
  class Generator
    Row = Struct.new(:trip_id, :school_route_id, :date, :trip_run_id, :trip_revision_id, :run_key, :slot_no, :part, :client_id, :kind, :trip_label,
                     :start_time, :end_time, :starts_at, :ends_at, :shift_minutes, :usual_start_time, :pax, :vehicle_id, :driver_id,
                     :operator_driver_id, :driver_name, :driver_phone, :operator_id, :original_vehicle_id, :price,
                     :trip_value, :operator_cost, :trip_assignment_id, :replacement_id, :skip_reason,
                     :original_driver_id, :original_operator_driver_id, keyword_init: true) do
      def identity = [ trip_id, school_route_id, date, trip_run_id, slot_no, part ]

      # Changes when anything Sync writes changes, so unchanged rows are skipped.
      def digest = trip_revision_id ? digest_of(trip_revision_id:, **values) : digest_without_revision
      # As it was before V9-R2 (a School Bus run still has none).
      def digest_without_revision = digest_of(values)

      private

      def values = to_h.except(:trip_id, :school_route_id, :date, :trip_run_id, :slot_no, :part, :trip_revision_id)
      def digest_of(hash) = Digest::MD5.hexdigest(hash.to_json)
    end

    # pattern: layers 1–2 only (Plan's Live, V4-F2): no stored-row changes, no replacements (route ones included).
    def initialize(context:, fleet:, replacements: nil, zone: Time.zone, pattern: false)
      @ctx = context
      @fleet = fleet
      @replacements = replacements
      @zone = zone
      @pattern = pattern
    end

    # existing: {identity => TripOccurrence}, the stored rows (their hand changes are layer 3).
    # Dates the calendar skips give rows too (skip_reason set, no price or pay) so Trip History can show them.
    def rows(trip, from, to, existing: {})
      skips = @ctx.trip_skips(trip, from, to)
      dates = (@ctx.trip_dates(trip, from, to) + skips.keys).sort
      return [] if dates.empty?

      existing = {} if @pattern
      replacement_index(from, to) unless @pattern
      pricers = {}
      # Each date by the revision in force on it (V9-R2): its timings, slots, times and prices.
      dates.chunk_while { |a, b| trip.revision_on(a) == trip.revision_on(b) }.flat_map do |part|
        on = trip.on(part.first)
        pricer = pricers[on.trip_revision.id] ||= Pricing::TripPrice.new(on, @ctx)
        part.flat_map { |date| rows_on(on, date, pricer, skips, existing) }
      end
    end

    private

    def rows_on(trip, date, pricer, skips, existing)
      runs = trip.corporate_shuttle? ? trip.runs.to_a : [ nil ]
      runs.each_with_index.flat_map do |run, k|
        (1..trip.vehicles_count).flat_map do |slot|
          row = base_row(trip, date, run, k, slot, pricer, runs.size, existing[[ trip.id, nil, date, run&.line_id, slot, 1 ]])
          next [ skipped(row, skips[date]) ] if skips.key?(date)

          replace(row, trip)
        end
      end
    end

    # A run the calendar skips: kept for history with why, without price, pay or cost.
    def skipped(row, reason)
      row.skip_reason = reason
      row.price = 0
      row.trip_value = 0
      row.operator_cost = nil
      row
    end

    def replacement_index(from, to) = @replacements ||= ReplacementIndex.new(from, to)

    def base_row(trip, date, run, run_index, slot, pricer, run_count, occ)
      base_start = run ? run.start_time : trip.start_time
      base_end = run ? run.end_time : trip.end_time
      # The usual start (V8-R6): the trip / timetable time of the date's revision (Every Run From makes one, V9-R2), before the
      # calendar's Changed Times / Early / Late and This Date Only.
      usual_start_time = base_start
      shift = @ctx.time_shift(trip.calendar_id, date, base_start, trip.direction) + occ&.shift_minutes.to_i
      start_time = usual_start_time + shift
      end_time = base_end + shift

      assignment = assignment_on(trip, run, slot, date)
      vehicle_id = if occ&.overridden?(:vehicle_id) then occ.vehicle_id
      elsif assignment then assignment.vehicle_id
      else planned_vehicle(trip, run, slot)
      end
      bus = Occurrences.vehicle_attrs(@fleet, trip, vehicle_id, date, start_time, minutes: end_time - start_time)
      if assignment && !occ&.overridden?(:vehicle_id)
        bus[:operator_id] = assignment.operator_id if assignment.to_operator?
        bus[:operator_cost] = assignment_pay(trip, assignment, date, end_time - start_time) || bus[:operator_cost] unless assignment.to_own?
      end
      bus[:operator_cost] = occ.operator_cost if occ&.overridden?(:operator_cost)

      Row.new(
        trip_id: trip.id, date:, trip_run_id: run&.line_id, trip_revision_id: trip.trip_revision.id, run_key: run&.key, slot_no: slot, part: 1, client_id: trip.client_id,
        kind: trip.kind, trip_label: label(trip, date, run_index, slot, run),
        start_time:, end_time:, starts_at: at(date, start_time), ends_at: at(date, end_time), shift_minutes: occ&.shift_minutes.to_i,
        usual_start_time:, pax: share(trip.pax, trip.vehicles_count, slot), price: pricer.run_price(slot:, date:, run:),
        trip_value: trip_value(trip, run, run_count), trip_assignment_id: assignment&.id, original_vehicle_id: nil,
        replacement_id: nil, driver_name: nil, driver_phone: nil, **bus
      )
    end

    # Layer 4: the replacement for the run, if any. A handover gives a second part on the new bus. A run that changes
    # driver keeps who had it (original_driver_id / original_operator_driver_id): they still see it, as Replaced.
    def replace(row, trip)
      return [ row ] if @pattern

      rep = @replacements.for(row.trip_id, row.date, row.trip_run_id, row.slot_no, row.vehicle_id, school_route_id: row.school_route_id)
      return [ row ] if rep.nil?

      before = [ row.driver_id, row.operator_driver_id ]
      row.replacement_id = rep.id
      rows = [ row ]
      case rep.kind
      when "drv" then new_driver(row, rep, row.vehicle_id)
      when "veh" then new_bus(row, rep, trip, keep_driver: true)
      when "crew" then new_bus(row, rep, trip, keep_driver: false)
      when "hand" then rows = handover(row, rep, trip)
      end
      rows.each { |r| keep_original_driver(r, before) }
    end

    def keep_original_driver(row, before)
      return if before.none? || [ row.driver_id, row.operator_driver_id ] == before || row.original_driver_id || row.original_operator_driver_id

      row.original_driver_id, row.original_operator_driver_id = before
    end

    def new_driver(row, rep, vehicle_id)
      if rep.driver_id || rep.operator_driver_id || rep.driver_name
        row.driver_id = rep.driver_id
        row.operator_driver_id = rep.operator_driver_id
        row.driver_name = rep.driver_id || rep.operator_driver_id ? nil : rep.driver_name
        row.driver_phone = rep.driver_id || rep.operator_driver_id ? nil : rep.driver_phone
      else
        d = @fleet.driver_on(vehicle_id, row.date, row.start_time)
        row.driver_id = d.is_a?(Driver) ? d.id : nil
        row.operator_driver_id = d.is_a?(OperatorDriver) ? d.id : nil
      end
    end

    # Vehicle Down keeps the original driver on the new bus; Crew Swap takes the new bus's driver (or the one picked).
    # Arranged by the operator: they pay, the run stays theirs. Arranged by us: the new bus's operator runs it.
    def new_bus(row, rep, trip, keep_driver:)
      row.original_vehicle_id = row.vehicle_id
      row.vehicle_id = rep.vehicle_id
      new_driver(row, rep, rep.vehicle_id) unless keep_driver
      return unless rep.arranged_by_us?

      row.operator_id = @fleet.operator_of(rep.vehicle_id)
      row.operator_cost = @fleet.own?(rep.vehicle_id) || trip.nil? ? nil : trip.run_operator_cost(row.end_time - row.start_time)
    end

    # Handover: part 1 on the original bus until the handover time, part 2 on the new bus from it; trip value shared.
    def handover(row, rep, trip)
      at_min = rep.handover_time
      at_min += 1440 if at_min < row.start_time - 60
      at_min = at_min.clamp(row.start_time + 1, row.end_time - 1)
      first_share, second_share = rep.shares
      second = row.dup
      row.end_time = at_min
      row.ends_at = at(row.date, at_min)
      row.trip_value = (row.trip_value.to_d * first_share).round(2)

      second.part = 2
      second.start_time = at_min
      second.starts_at = at(second.date, at_min)
      second.price = 0
      second.trip_value = (second.trip_value.to_d * second_share).round(2)
      new_bus(second, rep, trip, keep_driver: false)
      [ row, second ]
    end

    def assignment_on(trip, run, slot, date) = Regular.assignment_on(trip, run, slot, date)

    # Agreed pay per run: per run as is; per day shared over the slots it covers; per month also over the month's run days;
    # per hour (Disposal) times the run's minutes.
    def assignment_pay(trip, assignment, date, minutes)
      return nil if assignment.pay_amount.nil?

      n = [ assignment.slots.size, 1 ].max
      amount = assignment.pay_amount.to_d
      amount = case assignment.pay_basis
      when "hour" then amount * minutes / 60
      when "day" then amount / n
      when "month" then amount / n / [ @ctx.trip_dates(trip, date.beginning_of_month, date.end_of_month).size, 1 ].max
      else amount
      end
      amount.round(2)
    end

    def planned_vehicle(trip, run, slot) = Regular.planned_vehicle(trip, run, slot)

    # Trip ID: TID + number for the day; vehicles get -n; a shuttle run gets -k counting runs x vehicles.
    def label(trip, date, run_index, slot, run)
      return trip.trip_id_on(date, slot) unless run

      base = trip.trip_id_on(date).sub(/-\d+\z/, "")
      "#{base}-#{(run_index * trip.vehicles_count) + slot}"
    end

    def trip_value(trip, run, run_count)
      value = run&.trip_value || (run&.direction == 2 && trip.trip_value_return) || trip.trip_value
      trip.corporate_shuttle? && trip.trip_value_per_day? ? (value.to_d / [ run_count, 1 ].max).round(2) : value
    end

    # Passengers shared over the vehicles: the first ones take the remainder.
    def share(total, count, slot)
      return total if count <= 1

      (total / count) + (slot <= total % count ? 1 : 0)
    end

    # Midnight is kept per date: two of these a row, and the zone lookup is most of a row's time.
    def at(date, minutes)
      @midnight ||= {}
      (@midnight[date] ||= @zone.local(date.year, date.month, date.day)) + minutes.minutes
    end
  end
end
