# Change the default driver of an own bus from the draft's date (driver nil = no default driver). Setting the driver the bus
# already has on that date drops the change. A driver taken from another bus leaves that bus with none (shown by the board and
# Compare, written by Apply).
module FleetPlan
  module Drafts
    class SetDriver < ApplicationService
      def initialize(draft:, vehicle_id:, driver_id:, lock_version: nil)
        @draft = draft
        @vehicle_id = vehicle_id.to_i
        @driver_id = driver_id.presence&.to_i
        @lock_version = lock_version
      end

      def call
        vehicle = Vehicle.kept.find(@vehicle_id)
        raise Error.new("#{vehicle.plate} is an operator's bus. Only your own buses have a default driver", field: :vehicle_id) unless vehicle.own?

        driver = @driver_id && Driver.find(@driver_id)
        raise Error.new("#{driver.name} is not an active driver. Pick an active driver", field: :driver_id) if driver && !driver.active?
        if driver&.account_suspended?
          raise Error.new("#{driver.name} #{AssignableDriverValidator::MESSAGE}. Pick another driver", field: :driver_id)
        end

        FleetPlanDraft.transaction do
          Drafts.lock!(@draft, @lock_version)
          current = Home.default_drivers([ vehicle ], @draft.effective_from)[vehicle.id]&.id
          row = @draft.drivers.find_or_initialize_by(vehicle_id: vehicle.id) { it.company_id = @draft.company_id }
          if driver&.id == current then row.destroy! if row.persisted?
          else row.update!(driver:)
          end
          row
        end
      end
    end
  end
end
