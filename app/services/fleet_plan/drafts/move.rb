# A card dropped on a bus in a draft (or Best Bus > Put on This Bus; vehicle nil = Move to Unassigned). Putting it back on the
# bus Live has is not a change (the move is dropped). Undo = the same call with the bus it had before (the FE keeps the steps).
module FleetPlan
  module Drafts
    class Move < ApplicationService
      def initialize(draft:, key:, vehicle_id:, lock_version: nil)
        @draft = draft
        @key = key.to_s
        @vehicle_id = vehicle_id.presence&.to_i
        @lock_version = lock_version
      end

      def call
        raise Error.new("Move an unconfirmed trip with PATCH /fleet_plan/unconfirmed_trips/:id", code: "unconfirmed_trip") if Unconfirmed.id_from(@key)

        vehicle = @vehicle_id && Vehicle.kept.find_by(id: @vehicle_id)
        raise Error.new("That bus is no longer in use. Pick another bus", field: :vehicle_id) if @vehicle_id && vehicle.nil?

        FleetPlanDraft.transaction do
          Drafts.lock!(@draft, @lock_version)
          item = Drafts.live(@draft).find { it.key == @key && !it.one_off }
          raise Error.new("This trip is not in Live on #{@draft.company.format_date(@draft.effective_from)}", code: "not_in_live", field: :key) unless item

          row = @draft.items.find_or_initialize_by(item_key: @key) do |r|
            r.assign_attributes(base_vehicle_id: item.vehicle_id, based_at: Time.current, company_id: @draft.company_id)
          end
          moved = vehicle&.id != item.vehicle_id
          row.update!(moved:, vehicle_id: moved ? vehicle&.id : nil)
          item
        end
      end
    end
  end
end
