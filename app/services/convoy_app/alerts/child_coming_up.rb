# Coming up (child bells, WIP D3a): a change the transport company set on a signed-in child's next leg (this afternoon,
# tomorrow morning, or the next bus day after a weekend): a different bus or a relief driver on a run starting
# within 4 days. Only the changed runs of routes
# with a signed-in child are read, then each affected child's legs (Child::Leg.upcoming) decide whether that run is the leg
# after the one shown on Home. Once per run + bus + driver. Run by AppAlertsJob inside each company.
module ConvoyApp
  module Alerts
    class ChildComingUp < ApplicationService
      WINDOW = 4.days

      def initialize(now: Time.current)
        @now = now
      end

      def call
        riders = FamilyRider.where(dependant_id: ChildSession.select(:dependant_id)).includes(school: :company).to_a
        return 0 if riders.empty?

        by_pair = riders.index_by { [ it.school_id, it.rid ] }
        routes = SchoolRouteRider.joins(school_route: :plan).where(rid: riders.map(&:rid).uniq, school_plans: { school_id: riders.map(&:school_id).uniq })
                                 .distinct.pluck(:school_route_id)
        runs = TripOccurrence.where(school_route_id: routes, date: Time.zone.today..(Time.zone.today + 4)).where.not(status: LiveMap::NOT_DRIVEN)
                             .where(starts_at: @now..(@now + WINDOW)).includes(:driver, :operator_driver, :vehicle,
                                                                               school_route: [ { plan: :school }, { stops: :riders }, { vehicle_changes: :vehicle } ]).to_a
        changed = runs.select { SchoolLeg.bus_changed?(it.vehicle, SchoolLeg.regular(it.school_route, it.date)) || SchoolLeg.relief(it) }
        return 0 if changed.empty?

        Children.write(changed.flat_map do |occ|
          school_id = occ.school_route.plan.school_id
          occ.school_route.stops.flat_map(&:riders).filter_map { by_pair[[ school_id, it.rid ]] }.uniq.filter_map { row(occ, it) }
        end)
      end

      private

      def row(occ, family_rider)
        dep = Dependant.find_by(id: family_rider.dependant_id) or return
        ride = Parents::Ride.new(dep, family_rider)
        return unless ride.present?

        _shown, after = Child::Leg.upcoming(ride, now: @now)
        return unless after&.occ&.id == occ.id

        card = Child::Home.coming_up(after, now: @now) or return
        { dependant_id: dep.id, company_id: occ.company_id, occurrence_id: occ.id, occurrence_date: occ.date, kind: "coming_up",
          title: "Coming up: #{card[:when].downcase}", body: "#{card[:title]}: #{card[:big]}. #{card[:sub]}", target: "home",
          dedupe_key: "coming:#{occ.id}:#{occ.date}:#{occ.vehicle_id}:#{occ.driver_id || occ.operator_driver_id}" }
      end
    end
  end
end
