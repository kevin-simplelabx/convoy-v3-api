# Create or update a trip from the trip form. A new Ad Hoc / Charter trip with a return creates two trips linked to
# each other (outbound and "(Return)"): the return copies the outbound and takes its own start, stops, standby and buses.
module Trips
  class Save < ApplicationService
    Result = Data.define(:trip, :return_trip, :contact)

    # Copied from the outbound trip onto its return.
    RETURN_COPY = %w[client_id client_site_id kind label starts_on days end_mode ends_on occurrence_count skip_public_holidays
                     calendar_id pax luggage_on luggage_cabin luggage_medium luggage_large luggage_extra_large luggage_oversized
                     vehicles_count requestor_name requestor_email requestor_phone guest_is_requestor guest_name guest_phone notes
                     business_unit project booking_ref price price_per price_set price_basis commission_kind commission_value trip_value trip_value_mode
                     trip_value_rounding operator_cost operator_cost_basis operator_cost_way operator_cancel_rule subcontracted service_for
                     contractor_contact_name contractor_contact_phone require_contractor_app partner_app_id
                     contractor_app_name contractor_app_android contractor_app_ios].freeze
    # Way back stops within this distance of a stop on the way there keep it one two-way trip for billing.
    TWO_WAY_METRES = 200

    def initialize(trip:, attributes:, user:, return_attributes: nil, save_contact: nil, trip_draft_id: nil, unconfirmed_trip_id: nil, sync: true)
      @sync = sync # false: Trips::SaveFrom syncs once the trip's revisions are settled
      @trip = trip
      @attributes = attributes
      @return_attributes = return_attributes.presence
      @user = user
      @save_contact = save_contact.presence
      @trip_draft_id = trip_draft_id.presence
      @unconfirmed_trip_id = unconfirmed_trip_id.presence
    end

    def call
      Trip.transaction do
        @trip.assign_attributes(@attributes)
        check_standby_place!(@trip, "Standby is on, but there is no place for it. Enter the standby location, or turn standby off")
        # A shuttle's Route Label is its one label (the sign on the bus, and its name when Trip Name is blank).
        raise Error.new("Enter the Route Label: it is the sign on the bus", field_code: "required", field: :route_label) if @trip.corporate_shuttle? && @trip.route_label.blank?
        @trip.created_by ||= @user
        creating = @trip.new_record?
        @trip.dry_run.created_by ||= @user if @trip.dry_run? && @trip.dry_run
        @trip.save!
        Timetable.call(@trip) if @trip.corporate_shuttle?
        # The stops asked for a photo follow Stop Photos until the driver has been briefed (V4-D1).
        @trip.dry_run.ask_photos! if @trip.dry_run? && @trip.dry_run.briefed_at.nil?
        check_standby_runs!
        return_trip = create_return! if creating && @return_attributes
        Occurrences::Sync.call(trips: [ @trip, return_trip ].compact) if @sync
        # V5-F3: the draft this trip was made from goes with it (the user's own only; already gone is fine)
        TripDraft.where(id: @trip_draft_id, user_id: @user.id).delete_all if creating && @trip_draft_id
        # V5-C2: Convert to Trip, the Plan unconfirmed trip it came from goes with it (the company's; already gone is fine)
        FleetPlanUnconfirmedTrip.where(id: @unconfirmed_trip_id).destroy_all if creating && @unconfirmed_trip_id
        contact = SaveContact.call(trip: @trip, kind: @save_contact[:kind]) if @save_contact
        Result.new(@trip, return_trip, contact)
      end
    end

    private

    # Somewhere Else needs the place; At the First Pick-up Point (same) needs only the minutes.
    def check_standby_place!(trip, message, prefix: nil)
      s = trip.standby
      return unless s && !s.marked_for_destruction? && !s.same && s.location.blank?

      raise Error.new(message, field_code: "required", field: [ prefix, "standby_attributes.location" ].compact.join("."))
    end

    # A shuttle with a Standby Area needs at least one run ticked for it (Needed For These Runs).
    def check_standby_runs!
      return unless @trip.corporate_shuttle? && @trip.standby && !@trip.standby.destroyed?
      return if @trip.runs.none? || @trip.runs.where(standby_needed: true).exists?

      raise Error.new("Tick at least one run that needs standby, or turn off Standby Area", field: :runs_attributes)
    end

    def create_return!
      raise Error.new("Only a new Ad Hoc / Charter trip can have a return. Remove the Way Back, or change the trip type", field: :return_trip) unless @trip.ad_hoc?

      ret = Trip.new(RETURN_COPY.index_with { @trip.public_send(it) })
      ret.client_end_customer_id = @trip.client_end_customer_id # V7-R1: a party row, not a column
      ret.bill_to = @trip.bill_to # V7-G1: the billed party row
      ret.assign_attributes(@return_attributes.except(:return_billing))
      check_standby_place!(ret, "Standby is on for the way back, but there is no place for it. Enter it on the Way Back tab, or turn it off", prefix: "return_trip")
      ret.title = "#{@trip.title} (Return)"
      ret.is_return = true
      ret.pair = @trip
      ret.created_by = @user
      ret.vehicle_requirements = @trip.vehicle_requirements.map { |r| TripVehicleRequirement.new(vehicle_type: r.vehicle_type, count: r.count) }
      copy_slots(ret) if ret.vehicle_slots.empty?
      check_return_time!(ret)
      save_return!(ret)
      @trip.update!(pair: ret, return_billing: billing_for(ret))
      ret
    end

    def copy_slots(ret)
      @trip.vehicle_slots.each { |s| ret.vehicle_slots.build(slot_no: s.slot_no, vehicle_id: s.vehicle_id, price: s.price) }
    end

    def check_return_time!(ret)
      return if ret.start_time.nil? || @trip.end_time.nil? || @trip.end_time >= 1440

      return if ret.start_time >= @trip.end_time

      from_stops = @trip.ad_hoc? && @trip.outbound_stops.any?(&:scheduled_time)
      raise Error.new("The return starts at #{TimeText.hm(ret.start_time)}, before the way there ends at #{TimeText.hm(@trip.end_time)}. " \
                      "Pick a later return start#{', or set the drop-off time yourself' unless from_stops}", field: "return_trip.start_time")
    end

    def save_return!(ret)
      ret.save!
    rescue ActiveRecord::RecordInvalid => e
      # "Way Back:" says which tab; the field carries the return_trip. prefix.
      error = ApiError.invalid(e.record, prefix: "return_trip")
      raise Error.new("Way Back: #{error[:message]}", details: error[:details],
                      fields: error[:fields].map { it.merge(message: "Way Back: #{it[:message]}") })
    end

    # Two-way while every stop on the way back is within 200 m of a stop on the way there; else billed as 2 one-way trips.
    # When a stop has no pin yet, the form's own answer is used.
    def billing_for(ret)
      there = @trip.outbound_stops.filter_map { |s| s.lat && [ s.lat, s.lng ] }
      back = ret.outbound_stops
      return @return_attributes[:return_billing].presence || "one_way" if back.any? { |s| s.lat.nil? } || there.empty?

      near = back.all? { |s| there.any? { |p| Geo.metres(p, [ s.lat, s.lng ]) <= TWO_WAY_METRES } }
      near ? "two_way" : "one_way"
    end
  end
end
