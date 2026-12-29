# Bus Details (E17) and the E11 that follows it (V8-B4, Q10), for runs made from a confirmed booking trip, to the person
# who booked (Bookings::Emails.booker: none for bookings made in Convoy OS):
#   - E17 once per run (booking_email_deliveries), 24 hours before its pick-up (BookingBusDetailsJob, every 15 minutes:
#     `SendDue`), or at once when the bus is assigned (or the trip confirmed) later than that;
#   - after E17, a new bus or driver on the run sends E11 by itself (no Notify tick), whatever made the change.
# Changes reach `after_change` from DriverApp::RunNotifications, which every writer of a run's bus / driver goes through
# (Sync, Move, drawer edits). A cancelled run tells nobody (V8-A3); a run with no bus waits for one.
module Bookings
  module BusEmails
    BEFORE = 24.hours
    # Runs whose bus / driver changes are passed on: wider than BEFORE so a run moved a little later is still seen.
    WATCH = 48.hours

    module_function

    def watch?(starts_at, now = Time.current) = starts_at.present? && starts_at > now && starts_at <= now + WATCH

    # entries: [{ id:, date:, before: { vehicle_id:, driver_id:, operator_driver_id: } | nil (a new run) }]. Runs after the
    # transaction commits.
    def after_change(entries)
      return if entries.empty?

      ActiveRecord.after_all_transactions_commit { changed(entries.uniq { [ it[:id], it[:date] ] }) }
    end

    def changed(entries, now: Time.current)
      keys = entries.map { [ it[:id], it[:date] ] }
      runs = TripOccurrence.where([ :id, :date ] => keys).includes(:vehicle, :driver, :operator_driver, :replacement, :trip_revision, trip: { booking_trip: :booking })
                           .index_by { [ it.id, it.date ] }
      sent = BookingEmailDelivery.bus_details_runs(runs.keys)
      entries.each do |e|
        run = runs[[ e[:id], e[:date] ]]
        trip = run&.trip&.booking_trip
        next unless trip&.approved? && run.scheduled? && run.starts_at > now

        if sent.include?([ run.id, run.date ]) then bus_change(run, trip, e[:before])
        elsif run.vehicle_id && run.starts_at <= now + BEFORE then Emails.bus_details(run, trip)
        end
      end
    end

    # Runs due their E17 in the current company: scheduled, with a bus, from a booking trip, pick-up within 24 hours.
    def due(now = Time.current)
      sent = BookingEmailDelivery.where(kind: "e17").where("booking_email_deliveries.occurrence_id = trip_occurrences.id AND " \
                                                           "booking_email_deliveries.occurrence_date = trip_occurrences.date")
      TripOccurrence.scheduled.where.not(vehicle_id: nil).where(starts_at: now..(now + BEFORE), date: now.to_date..(now + BEFORE).to_date)
                    .where(trip_id: Trip.where.not(booking_trip_id: nil).select(:id)).where.not(sent.arel.exists)
    end

    # E17 for every due run of the current company; how many were queued.
    def send_due(now = Time.current)
      due(now).includes(:trip_revision, trip: { booking_trip: :booking }).to_a.count do |run|
        trip = run.trip.booking_trip
        trip&.approved? && Emails.bus_details(run, trip)
      end
    end

    # E11 when the bus or the driver differs from before (a run with no bus now waits for its next one).
    def bus_change(run, trip, before)
      return if before.nil? || run.vehicle_id.nil?

      bus = before[:vehicle_id] != run.vehicle_id
      driver = before.values_at(:driver_id, :operator_driver_id) != [ run.driver_id, run.operator_driver_id ]
      return unless bus || driver

      fields = { reason: run.replacement&.reason.presence }
      if driver
        info = run.decorate.customer_driver_info
        old = Driver.find_by(id: before[:driver_id]) || OperatorDriver.find_by(id: before[:operator_driver_id])
        fields.merge!(new_driver: info&.dig(:name), new_driver_phone: PhoneNormalizer.display(info&.dig(:phone)), old_driver: old&.customer_name)
      end
      fields.merge!(new_vehicle: run.vehicle.plate, old_vehicle: Vehicle.with_discarded.find_by(id: before[:vehicle_id])&.plate) if bus
      Emails.bus_change(run, trip, **fields)
    end
  end
end
