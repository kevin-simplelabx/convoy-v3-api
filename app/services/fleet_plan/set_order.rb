# Saves the manual bus order of the Plan board for everyone (Drag a bus column by its header): the listed buses take positions
# 0, 1, 2… in that order; own buses that already had a position but are not listed follow, in their old order. A goal row with
# nothing else set is removed when its position is cleared. Unassigned is always first and is not part of the order.
#   FleetPlan::SetOrder.call(vehicle_ids: [3, 1, 2]) → [Vehicle] in the saved order
module FleetPlan
  class SetOrder < ApplicationService
    MAX = 500

    def initialize(vehicle_ids:)
      @ids = Array(vehicle_ids).map { Integer(it.to_s, exception: false) }
    end

    def call
      refuse!("Send vehicle_ids: the buses in the order to save") if @ids.empty?
      refuse!("vehicle_ids must be bus ids") if @ids.include?(nil)
      refuse!("A bus is listed twice") if @ids.uniq.size != @ids.size
      refuse!("Too many buses (#{MAX} at most)") if @ids.size > MAX

      vehicles = Vehicle.kept.where(id: @ids).index_by(&:id)
      missing = @ids - vehicles.keys
      raise Error.new("Bus not found: #{missing.join(', ')}", code: "not_found", field: :vehicle_ids) if missing.any?

      FleetPlanVehicleGoal.transaction do
        goals = FleetPlanVehicleGoal.where.not(position: nil).order(:position, :id).to_a.index_by(&:vehicle_id)
        rest = goals.keys - @ids
        (@ids + rest).each_with_index { |id, i| save(id, goals[id], i) }
      end
      @ids.map { vehicles[it] }
    end

    private

    def refuse!(message) = raise(Error.new(message, field: :vehicle_ids))

    def save(vehicle_id, goal, position)
      return if goal && goal.position == position

      goal ||= FleetPlanVehicleGoal.find_or_initialize_by(vehicle_id:)
      goal.position = position
      goal.save!
    end
  end
end
