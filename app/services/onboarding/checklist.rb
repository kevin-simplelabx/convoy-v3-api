# Get Started checklist of a new company (Convoy OS > Today > Dashboard): six steps worked out from the company's own
# records, so each one ticks itself. Also the tour flag and whether the checklist shows by itself.
module Onboarding
  class Checklist < ApplicationService
    STEPS = %w[vehicle pay driver default_driver trip trip_on_bus].freeze
    BUS_DAYS_BACK = 30
    BUS_DAYS_AHEAD = 60

    # company: the company worked on; user: who asks (Hide is per user; a Convoy Admin viewing a company never gets the card).
    def initialize(company:, user:)
      @company = company
      @user = user
    end

    def call
      ActsAsTenant.with_tenant(@company) do
        done = steps
        all_done = done.values.all?
        hidden = @user.get_started_hidden_at.present?
        {
          tour_done: @company.tour_done_at.present?,
          tour_auto: tour_auto?(done),
          checklist: {
            show: show?(hidden, all_done), hidden:, done_count: done.values.count(true), total: STEPS.size,
            steps: STEPS.map { |key| { key:, done: done[key] } }
          },
          all_done:
        }
      end
    end

    private

    # The checklist shows by itself for a company that started empty, until it is hidden or finished (an established
    # company opens it from the account menu: the FE shows it then). A Convoy Admin viewing a company never sees it.
    def show?(hidden, all_done) = !@user.convoy_admin? && @company.started_empty? && !hidden && !all_done

    # The tour starts by itself once for a new company that has no vehicle and no trip yet.
    def tour_auto?(done) = !@user.convoy_admin? && @company.started_empty? && @company.tour_done_at.nil? && !done["vehicle"] && !done["trip"]

    def steps
      own_vehicle = Vehicle.kept.own.exists?
      driver = Driver.kept.where(status: %w[pending active]).exists?
      trip = Trip.kept.exists?
      {
        "vehicle" => own_vehicle,
        # Driver pay is done once the company has a pay scheme or gave a driver one; a company that already runs trips with
        # its own drivers and buses has it set up.
        "pay" => PayScheme.kept.exists? || DriverPayScheme.exists? || (own_vehicle && driver && trip),
        "driver" => driver,
        "default_driver" => VehicleDriverSchedule.where.not(driver_id: nil).exists?,
        "trip" => trip,
        "trip_on_bus" => trip && on_bus?
      }
    end

    def on_bus?
      today = Date.current
      TripOccurrence.visible.where(date: (today - BUS_DAYS_BACK)..(today + BUS_DAYS_AHEAD)).where.not(vehicle_id: nil).where.not(status: "cancelled").exists?
    end
  end
end
