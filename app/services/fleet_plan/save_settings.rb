# Plan > Goals and Costs save (V4-F1; three bands and Use Records V6-E1): the targets, the stretch %, the fixed cost lines, the
# per-km rates, the Use Records switches and the company depot in one transaction. Only what is sent changes. `attributes` (string keys):
#   target_small, target_mid (null / "" = follows target_big), target_big, stretch_pct, use_records_energy, use_records_maintenance
#   fixed  { "instalment" => { "s" => 3200, "m" => 4200, "b" => 5200, "use_records" => true }, ... } (inspection / gps: use_records true = 422)
#   rates  { "diesel" => { "s" => { "energy" => 0.35, "maintenance" => 0.08 }, "m" => { ... }, "b" => { ... } }, ... }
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
        top = @attributes.slice(:target_small, :target_mid, :target_big, :stretch_pct, :use_records_energy, :use_records_maintenance)
        top[:target_mid] = top[:target_mid].presence if top.key?(:target_mid)
        @setting.update!(top)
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
        row = @setting.fixed_lines.find { it.line == line } or raise Error.new("#{line} is not a fixed cost line", field: "fixed.#{line}")
        values = values.with_indifferent_access
        changes = { s_amount: :s, m_amount: :m, b_amount: :b, use_records: :use_records }.filter_map { |column, key| [ column, values[key] ] if values.key?(key) }.to_h
        save_row(row, changes) { |column| "fixed.#{line}.#{column.delete_suffix('_amount')}" }
      end
    end

    def rates
      (@attributes[:rates] || {}).each do |energy, sizes|
        row = @setting.rates.find { it.energy == energy } or raise Error.new("#{energy} is not an energy type. Use diesel, hybrid or electric", field: "rates.#{energy}")
        sizes = sizes.with_indifferent_access
        changes = FleetPlan::SIZES.map(&:to_s).product(%w[energy maintenance]).filter_map { |size, kind| [ :"#{size}_#{kind}", sizes[size][kind] ] if sizes[size]&.key?(kind) }.to_h
        save_row(row, changes) { |column| "rates.#{energy}.#{column.sub('_', '.')}" }
      end
    end

    def shared
      return unless @attributes.key?(:shared)

      rows = Array(@attributes[:shared]).map { it.to_h.with_indifferent_access }
                                        .reject { it[:name].to_s.strip.empty? && it[:amount].to_s.strip.empty? }
      @setting.shared_costs.destroy_all
      rows.each_with_index do |row, i|
        cost = @setting.shared_costs.build(company_id: @setting.company_id, position: i)
        save_row(cost, { name: row[:name], amount: row[:amount].presence || 0 }) { |column| "shared[#{i}].#{column}" }
      end
      @setting.shared_costs.reset
    end

    # Saves a child row; a refused one names the param as sent (the block turns the column into its path).
    def save_row(row, changes)
      row.assign_attributes(changes)
      return if row.save

      error = ApiError.invalid(row)
      fields = error[:fields].map { it.merge(field: yield(it[:field])) }
      raise Error.new(error[:message], details: error[:details], fields:)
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
