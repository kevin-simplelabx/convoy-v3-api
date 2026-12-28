# Record a booking or save changes from the booking form: the booking, its days and their trips with points, standby
# areas and vehicles (all sent each time; days and trips matched by id). Approved and rejected trips are locked: they
# keep their values and can't be removed. Each open trip's estimate is worked out again from the client's rate card.
# actor: a Convoy OS user (Trips › Bookings), a client user (Client Portal / Convoy App school account, new bookings only)
# or an app account (Convoy App Personal / Pay Myself, new bookings only). Self-service (client user, app account) also
# needs: the first day today or later, passengers and enough seats for them, vehicle types the client may book (Bookable
# Vehicles); no standby areas; a client user also the site (one they cover) when the client has sites.
# source: where it was made (console, portal, app, public); default by actor. A new booking keeps a copy of its client's
# cancellation policy (Cancellations::Policy.copy_to!) and When They Pay with the Payment Terms (V3 F2).
# A new public request has no client (V7-R8c). The first time one is picked, its policy, When They Pay and terms are
# copied then and the open trips are priced on its rate card. The client is fixed once a trip has been approved.
module Bookings
  class Save < ApplicationService
    BOOKING_FIELDS = %i[client_id client_site_id client_end_customer_id service_for coordinator_name coordinator_org
                        coordinator_email coordinator_phone po_number cost_centre notes title client_bill_fund_id].freeze
    PERMIT = [ *BOOKING_FIELDS, { days: [ :id, :date, { trips: [ :id, *TripBuilder::PERMIT ] } ] } ].freeze

    # pricer: prices the open trips instead of the client's card (the Public Booking Form's card, V7-E2).
    def initialize(booking:, params:, actor:, lock_version: nil, source: nil, pricer: nil)
      @booking = booking
      @params = params.to_h.deep_symbolize_keys
      @actor = actor
      @portal = actor.is_a?(ClientUser) || actor.is_a?(AppAccount)
      @lock_version = lock_version
      @source = source || ({ ClientUser => "portal", AppAccount => "app" }[actor.class])
      @pricer = pricer
    end

    def call
      Booking.transaction do
        check_lock
        @booking.assign_attributes(@params.slice(*BOOKING_FIELDS))
        check_booking
        @old_days = @booking.days.includes(trips: [ :points, :standbys, { vehicles: :vehicle_type } ]).index_by(&:id)
        @old_trips = @old_days.values.flat_map(&:trips).index_by(&:id)
        @days = build_days
        remove_missing
        check_prepaid
        check_days
        estimate
        persist
        if @changed
          ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Bookings.call(booking: @booking, kind: "changed") }
          Emails.update(@booking, "changed", trips: @changed, was: @was_times)
        end
        @booking
      end
    end

    private

    def check_lock
      return if @booking.new_record?
      if @booking.approval&.waiting?
        raise Error, "Waiting for #{@booking.client.name}'s own approval in the Client Portal. It can't be changed until then"
      end

      raise ActiveRecord::StaleObjectError.new(@booking, "update") if !@lock_version.nil? && @lock_version.to_i != @booking.lock_version

      @booking.updated_at = Time.current
    end

    def check_booking
      check_client_change
      invalid!("Pick the client", :client_id, "required") if !new_public_request? && (@booking.client.nil? || @booking.client.discarded?)
      invalid!("Enter the name of the booking coordinator", :coordinator_name, "required") if @booking.coordinator_name.blank?
      invalid!("That site is not one of this client's. Pick a site of this client", :client_site_id) if @booking.client_site && @booking.client_site.client_id != @booking.client_id
      invalid!("That End Customer is not one of this client's. Pick one from the list", :client_end_customer_id) if @booking.client_end_customer && @booking.client_end_customer.main_contractor_id != @booking.client_id
      invalid!("That fund is not one of this client's. Pick a fund of this client", :client_bill_fund_id) if @booking.bill_fund && (@booking.bill_fund.client_id != @booking.client_id || @booking.bill_fund.discarded?)
      check_portal_site if @actor.is_a?(ClientUser)

      @booking.service_for = @booking.client_end_customer.name if @booking.client_end_customer && @booking.service_for.blank?
    end

    def new_public_request? = @booking.new_record? && @source.to_s == "public" && @booking.client_id.nil?

    # An approved trip (also one cancelled since) has Scheduler runs and money under this client.
    def check_client_change
      return unless @booking.persisted? && @booking.client_id_changed? && @booking.trips.where.not(approved_at: nil).exists?

      raise Error.new("The client can't be changed once a trip of this booking is approved. Make a new booking for another client", code: "client_locked", field: :client_id)
    end

    def build_days
      list = Array(@params[:days])
      invalid!("Add at least one day to the booking", :days, "required") if list.empty?
      invalid!("A booking takes up to #{Booking::MAX_DAYS} days. Remove some, or make a second booking", :days) if list.size > Booking::MAX_DAYS

      list.each_with_index.map do |d, n|
        day = d[:id].present? ? @old_days.fetch(d[:id].to_i) { raise ActiveRecord::RecordNotFound } : BookingDay.new
        day.date = parse_date(d[:date])
        trips = Array(d[:trips])
        invalid!("#{label(day)}: add at least one trip", "days[#{n}].trips", "required") if trips.empty?
        invalid!("#{label(day)}: a day takes up to #{Booking::MAX_TRIPS_A_DAY} trips. Remove one", "days[#{n}].trips") if trips.size > Booking::MAX_TRIPS_A_DAY

        [ day, trips.each_with_index.map { |t, i| build_trip(day, t, i) } ]
      end
    end

    def build_trip(day, params, position)
      trip = params[:id].present? ? @old_trips.fetch(params[:id].to_i) { raise ActiveRecord::RecordNotFound } : BookingTrip.new
      if trip.locked?
        trip.day = day
        trip.position = position
        return trip
      end

      before = TripSummary.call(trip, trip.day.date) if trip.persisted?
      (@old_vehicles ||= {})[trip.id] = vehicle_counts(trip.vehicles) if trip.persisted?
      trip.day = day
      trip.position = position
      old_points = trip.persisted? ? trip.points.map(&:dup) : []
      [ trip.points, trip.standbys, trip.vehicles ].each(&:delete_all) if trip.persisted?
      TripBuilder.call(trip, @portal ? params.except(:standby, :return_standby) : params, old_points:)
      track_changes(trip, before, day) if before
      trip
    end

    # An edit to a trip the client asked for waits for the client to acknowledge it (Pending Client Acknowledgement).
    def track_changes(trip, before, day)
      items = TripSummary.changes(before, TripSummary.call(trip, day.date))
      return if items.empty?

      trip.mark_changed
      (@changed ||= []) << trip
      (@was_times ||= {})[trip.id.to_s] = before["Pick-up time"] # E9 "8:15 AM (was 8:30 AM)"
      trip.assign_attributes(acknowledged_at: nil, acknowledged_by_name: nil, acknowledged_how: nil)
      trip.changes_made.build(items:, changed_by: @actor)
    end

    def remove_missing
      kept_days = @days.map(&:first)
      kept_trips = @days.flat_map(&:last)
      (@old_trips.values - kept_trips).each do |t|
        raise Error, "An approved or declined trip can't be removed. Reload the booking to see it" if t.locked?
      end
      @remove_trips = @old_trips.values - kept_trips
      @remove_days = @old_days.values - kept_days
    end

    # A booking paid in the Convoy App (prepaid) keeps what was paid: a trip can't be removed (decline it, which refunds
    # it) and no trip or vehicle can be added (a new booking does that). Times, stops and contact may still change.
    def check_prepaid
      return unless @booking.persisted? && @booking.paid_by_self?

      raise Error, "This booking was paid in the Convoy App. Decline the trip instead of removing it: the client is refunded" if @remove_trips.any?

      trips = @days.flat_map(&:last)
      raise Error, "This booking was paid in the Convoy App. Trips can't be added: make a new booking" if trips.any?(&:new_record?)

      added = trips.any? do |t|
        before = @old_vehicles&.dig(t.id) or next false
        vehicle_counts(t.vehicles).any? { |type_id, count| count > before.fetch(type_id, 0) }
      end
      raise Error, "This booking was paid in the Convoy App. Vehicles can't be added or changed to another type: make a new booking" if added
    end

    def vehicle_counts(vehicles) = vehicles.each_with_object(Hash.new(0)) { |v, h| h[v.vehicle_type_id] += v.count.to_i }

    def check_days
      dates = @days.map { |d, _| d.date }
      if (n = dates.index(nil))
        invalid!("Pick the date of day #{n + 1}", "days[#{n}].date", "required")
      end
      if (n = dates.each_index.find { dates.index(dates[it]) != it })
        invalid!("Two days are on #{Company.date_text(dates[n])}. Change one of the dates", "days[#{n}].date")
      end
      invalid!("The days are more than #{Booking::MAX_SPAN_DAYS} days apart. Put later days in a new booking", :days) if (dates.max - dates.min).to_i > Booking::MAX_SPAN_DAYS
      invalid!("#{Company.date_text(dates.min)} has passed. Pick today or a later date", "days[#{dates.index(dates.min)}].date") if @portal && dates.min < Date.current

      types = bookable_types.index_by(&:id)
      @days.each_with_index do |(day, trips), n|
        trips.each_with_index { |t, i| check_trip(day, t, types, "days[#{n}].trips[#{i}]") unless t.locked? }
      end
    end

    # path: where the trip sits in the params, "days[0].trips[1]".
    def check_trip(day, trip, types, path)
      at = label(day)
      out = trip.points.select { |p| p.leg == "out" }
      back = trip.points.select { |p| p.leg == "back" }
      check = ->(text, field, code = "invalid") { invalid!("#{at}: #{text}", "#{path}.#{field}", code) }
      check.("pick the trip type", "kind", "required") unless BookingTrip.kinds.key?(trip.kind)
      check.("enter the pick-up time", "start_time", "required") if trip.start_time.nil?
      check.("enter the pick-up point", "points[0].name", "required") if out.first.nil? || out.first.name.blank?
      check.("enter the drop-off point", "points[#{[ out.size - 1, 1 ].max}].name", "required") if !trip.disposal? && (out.size < 2 || out.last.name.blank?)
      if (n = (1...out.size - 1).find { out[it].name.blank? })
        check.("stop #{n + 1} is empty. Enter its name, or remove it", "points[#{n}].name", "required")
      end
      check.("a trip takes up to #{BookingTrip::MAX_STOPS} stops. Remove some", "points") if [ out.size - 2, back.size - 2 ].max > BookingTrip::MAX_STOPS
      check.("set each point to pick-up, drop-off or both", "points") if trip.points.any? { |p| !BookingTripPoint::USES.include?(p.use) }
      if trip.two_way?
        check.("the return time must be after the pick-up time. Pick a later return time", "return_time") unless trip.return_time.to_i > trip.start_time
        check.("enter the drop-off on the way back", "back_points", "required") if back.size == 1 || (back.size >= 2 && back.last.name.blank?)
      end
      # At the First Pick-up Point needs no place, on either way (R20: the HTML's way-back check missed it).
      check.("enter the standby area, or turn it off", "standby.location", "required") if trip.standbys.any? { |s| s.leg == "out" && !s.same && s.location.blank? }
      check.("enter the standby area for the return, or turn it off", "return_standby.location", "required") if trip.standbys.any? { |s| s.leg == "back" && !s.same && s.location.blank? }
      check.("enter the disposal hours", "hours", "required") if trip.disposal? && !trip.hours.to_d.positive?
      check.("pick vehicle types the company offers", "vehicles") if trip.vehicles.any? { |v| !types.key?(v.vehicle_type_id.to_i) }
      check.("the same vehicle type is picked twice. Change the count instead", "vehicles") if trip.vehicles.map(&:vehicle_type_id).uniq.size != trip.vehicles.size

      count = trip.vehicles.sum(&:count)
      check.("request at least one vehicle", "vehicles", "required") if count.zero?
      check.("a trip takes up to #{BookingTrip::MAX_VEHICLES} vehicles. Lower the count", "vehicles") if count > BookingTrip::MAX_VEHICLES
      check_portal_seats(trip, types, check) if @portal
    end

    # Vehicle types the company offers; in the portal only those the client may book (none picked = every one offered).
    def bookable_types
      types = VehicleType.enabled_for(ActsAsTenant.current_tenant)
      return types unless @portal

      picked = @booking.client.bookable_vehicle_types.pluck(:vehicle_type_id)
      picked.empty? ? types : types.where(id: picked)
    end

    def check_portal_seats(trip, types, check)
      check.("enter the number of passengers", "pax", "required") unless trip.pax.to_i.positive?

      seats = trip.vehicles.sum { |v| v.count * types.fetch(v.vehicle_type_id.to_i).seats.to_i }
      check.("#{trip.pax} passengers but #{seats} seats. Add a vehicle or pick a bigger one", "vehicles") if seats < trip.pax
    end

    def check_portal_site
      invalid!("Pick the site this booking is for", :client_site_id, "required") if @booking.client_site.nil? && @actor.client_has_sites?
      invalid!("That site is not one of yours. Pick one of your sites", :client_site_id) if @booking.client_site && !@actor.covers?(@booking.client_site_id)
    end

    def estimate
      pricer = @pricer || Estimate.pricer_for(@booking.client)
      @days.each do |day, trips|
        trips.reject(&:locked?).each do |t|
          result = Estimate.call(client: @booking.client, trip: t, date: day.date, pricer:)
          t.estimate_amount = result.amount
          t.estimate_lines = result.lines
        end
      end
      @booking.estimate_amount = @days.flat_map(&:last).reject { |t| t.rejected? || t.cancelled? }.sum(&:estimate_amount)
    end

    # Days are saved after moved ones step aside (unique booking + date); trips after their days; removed days last,
    # once their kept trips have moved to another day.
    def persist
      created = @booking.new_record?
      first_client = !created && @booking.client_id_was.nil? && !@booking.client_id.nil?
      copy_payment_terms if first_client
      if created
        @booking.number = Booking.next_number(ActsAsTenant.current_tenant)
        @booking.source = @source if @source
        @booking.stamp_actor(:created, @actor)
        copy_payment_terms
      end
      @booking.save!
      # A copy of the client's cancellation policy as it is now: later changes only affect new bookings (V3 F1).
      # A public request first got the company's policy; the client picked now replaces it.
      @booking.cancellation_policy&.destroy! if first_client
      Cancellations::Policy.copy_to!(@booking) if created || first_client
      days = @days.map(&:first)
      days.select { |d| d.persisted? && d.date_changed? }.each_with_index do |d, i|
        date = d.date
        d.update_columns(date: Date.new(1900, 1, 1) + i)
        d.date = date
      end
      @days.each do |day, trips|
        day.booking = @booking
        trips.each { |t| t.booking = @booking }
        day.save!
        trips.each { |t| t.update!(day:) }
      end
      @remove_trips.each(&:destroy!)
      @remove_days.each { |d| d.reload.destroy! }
    end

    # When They Pay and the Payment Terms at submission (V3 F2): a later change to the client only affects new bookings.
    def copy_payment_terms
      @booking.assign_attributes(payment_timing: @booking.client&.payment_timing, payment_terms_days: @booking.client&.terms_days)
    end

    def parse_date(value)
      value.present? ? Date.iso8601(value.to_s) : nil
    rescue Date::Error
      nil
    end

    def invalid!(message, field, code = "invalid") = raise(Error.new(message, fields: [ { field: field.to_s, code:, message: } ]))

    def label(day) = day.date ? Company.date_text(day.date) : "A day"
  end
end
