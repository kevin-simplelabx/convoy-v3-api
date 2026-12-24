# E11: when the Replace dialog's Notify box picks Email, everyone told gets a driver / vehicle change email for their
# trip: guests = each affected trip's requestor (the booker for trips made from a booking), parents = the guardians
# with an email of every rider on the affected School Bus runs. One email per person and trip or route, about its
# first affected run. Drivers by their customer name (Display Name, else first name). A booking run that had its Bus
# Details is left out of guests: its booker gets E11 by itself (Bookings::BusEmails, V8-B4).
module Replacements
  class Emails
    DRIVER_KINDS = %w[drv crew hand].freeze
    VEHICLE_KINDS = %w[veh crew hand].freeze

    # Queues the emails once the replacement's transaction commits.
    def self.later(rep, audiences) = ActiveRecord.after_all_transactions_commit { new(rep, audiences).call }

    def initialize(rep, audiences)
      @rep = rep
      @audiences = Array(audiences)
    end

    def call
      runs = Affected.runs(@rep).includes(:trip, school_route: { plan: :school }).order(:date, :start_time).to_a
      people = []
      people += guests(runs) if @audiences.include?("guests")
      people += parents(runs) if @audiences.include?("parents")
      people.uniq { [ it[:email].downcase, it[:run].trip_id, it[:run].school_route_id ] }
            .each { ReplacementMailer.change(@rep, it[:run], it[:email], it[:name], **fields).deliver_later }
    end

    private

    def guests(runs)
      told = BookingEmailDelivery.bus_details_runs(runs.map { [ it.id, it.date ] })
      runs.select(&:trip_id).reject { told.include?([ it.id, it.date ]) }.uniq(&:trip_id).filter_map do |run|
        trip = run.trip
        { email: trip.requestor_email, name: trip.requestor_name.presence || trip.guest_name, run: } if trip.requestor_email.present?
      end
    end

    def parents(runs)
      runs.select(&:school_route_id).uniq(&:school_route_id).flat_map do |run|
        route = run.school_route
        rids = SchoolRouteRider.where(school_route: route).pluck(:rid)
        families = Family.where(id: FamilyRider.where(school: route.school, rid: rids).select(:family_id)).includes(:guardians)
        families.flat_map(&:guardians).select { it.email.present? }.map { { email: it.email, name: it.name, run: } }
      end
    end

    # The change, the same for everyone: who drives and which bus, before and after.
    def fields
      @fields ||= begin
        fleet = Occurrences::Fleet.new
        old_driver = fleet.driver_on(@rep.original_vehicle_id, @rep.starts_on)
        out = { reason: @rep.reason.presence }
        if DRIVER_KINDS.include?(@rep.kind)
          driver = @rep.driver || @rep.operator_driver || (@rep.vehicle_id && fleet.driver_on(@rep.vehicle_id, @rep.starts_on))
          out.merge!(new_driver: driver&.customer_name || @rep.driver_name.presence, old_driver: old_driver&.customer_name,
                     new_driver_phone: driver&.phone_display || PhoneNormalizer.display(@rep.driver_phone.presence))
        end
        out.merge!(new_vehicle: @rep.vehicle&.plate, old_vehicle: @rep.original_vehicle.plate) if VEHICLE_KINDS.include?(@rep.kind)
        out
      end
    end
  end
end
