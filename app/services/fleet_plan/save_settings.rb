# Plan > Goals and Costs save (V4-F1): the targets, the stretch %, the fixed cost lines, the per-km rates and the company depot in one
# transaction. Only what is sent changes. `attributes` (string keys):
#   target_small, target_big, stretch_pct
#   fixed  { "instalment" => { "small" => 3200, "big" => 0, "source" => "standard" | "records" }, ... }
#   rates  { "diesel" => { "small" => { "energy" => 0.35, "maintenance" => 0.08 }, "big" => { ... } }, ... }
#   shared [ { "name" =>, "amount" => } ] (the whole list, in order; a row with no name and no amount is dropped, a blank name = "Shared cost")
#   depot  { "address" =>, "lat" =>, "lng" => } (an empty address clears the depot and its pin)
module FleetPlan
  class SaveSettings < ApplicationService
    def initialize(setting:, attributes:)
      @setting = setting
      @attributes = attributes.to_h.with_indifferent_access
    end

    def call
      FleetPlanSetting.transaction do
        @setting.update!(@attributes.slice(:target_small, :target_big, :stretch_pct))
        fixed
        rates
        shared
        depot
      end
      @setting.reload
    end

    private

    def fixed
      (@attributes[:fixed] || {}).each do |line, values|
        row = @setting.fixed_lines.find { it.line == line } or raise Error, "#{line} is not a fixed cost line"
        values = values.with_indifferent_access
        row.update!({ small_amount: :small, big_amount: :big, source: :source }.filter_map { |column, key| [ column, values[key] ] if values.key?(key) }.to_h)
      end
    end

    def rates
      (@attributes[:rates] || {}).each do |energy, sizes|
        row = @setting.rates.find { it.energy == energy } or raise Error, "#{energy} is not an energy type (diesel, hybrid, electric)"
        sizes = sizes.with_indifferent_access
        row.update!(%w[small big].product(%w[energy maintenance]).filter_map { |size, kind| [ :"#{size}_#{kind}", sizes[size][kind] ] if sizes[size]&.key?(kind) }.to_h)
      end
    end

    def shared
      return unless @attributes.key?(:shared)

      rows = Array(@attributes[:shared]).map { it.to_h.with_indifferent_access }
                                        .reject { it[:name].to_s.strip.empty? && it[:amount].to_s.strip.empty? }
      @setting.shared_costs.destroy_all
      rows.each_with_index do |row, i|
        @setting.shared_costs.create!(company_id: @setting.company_id, name: row[:name], amount: row[:amount].presence || 0, position: i)
      end
      @setting.shared_costs.reset
    end

    def depot
      return unless @attributes.key?(:depot)

      d = (@attributes[:depot] || {}).with_indifferent_access
      company = @setting.company
      address = d[:address].to_s.squish.presence
      company.update!(depot_address: address, depot_lat: address && d[:lat].presence, depot_lng: address && d[:lng].presence)
    end
  end
end
