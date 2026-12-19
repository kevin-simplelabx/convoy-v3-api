# Plan > Goals and Costs (one row per company, made with its defaults on first use): the revenue target of a small / big bus, the
# stretch goal as a % above the target, the 7 fixed cost lines (fleet_plan_fixed_lines) and the energy / maintenance per km by
# energy type (fleet_plan_rates). The company depot is `companies.depot_address` + `depot_lat` / `depot_lng`.
# == Schema Information
#
# Table name: fleet_plan_settings
# Database name: primary
#
#  id           :bigint           not null, primary key
#  stretch_pct  :decimal(5, 2)    default(20.0), not null
#  target_big   :decimal(12, 2)   default(10000.0), not null
#  target_small :decimal(12, 2)   default(7500.0), not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  company_id   :bigint           not null
#
# Indexes
#
#  index_fleet_plan_settings_on_company_id  (company_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#
class FleetPlanSetting < ApplicationRecord
  include TenantScoped
  audited

  belongs_to :company
  has_many :fixed_lines, -> { order(:id) }, class_name: "FleetPlanFixedLine", dependent: :destroy, inverse_of: :setting
  has_many :rates, -> { order(:id) }, class_name: "FleetPlanRate", dependent: :destroy, inverse_of: :setting
  has_many :shared_costs, -> { order(:position, :id) }, class_name: "FleetPlanSharedCost", dependent: :destroy, inverse_of: :setting

  validates :target_small, :target_big, :stretch_pct, numericality: { greater_than_or_equal_to: 0 }

  # The current company's settings, created with the defaults when missing.
  def self.current
    find_by(company_id: ActsAsTenant.current_tenant.id) || create_defaults!
  rescue ActiveRecord::RecordNotUnique
    find_by!(company_id: ActsAsTenant.current_tenant.id)
  end

  def self.create_defaults!
    transaction do
      create!(company: ActsAsTenant.current_tenant).tap do |s|
        FleetPlan::FIXED_DEFAULTS.each { |line, d| s.fixed_lines.create!(company_id: s.company_id, line:, small_amount: d[:small], big_amount: d[:big]) }
        FleetPlan::RATE_DEFAULTS.each do |energy, d|
          s.rates.create!(company_id: s.company_id, energy:, small_energy: d[:small][:energy], small_maintenance: d[:small][:maintenance],
                          big_energy: d[:big][:energy], big_maintenance: d[:big][:maintenance])
        end
      end
    end
  end

  def config
    FleetPlan::Config.new(
      target_small:, target_big:, stretch_pct:,
      fixed: fixed_lines.to_h { [ it.line, { small: it.small_amount, big: it.big_amount, source: it.source } ] },
      shared: shared_costs.select { it.amount.positive? }.map { { id: it.id, name: it.name, amount: it.amount } },
      rates: rates.to_h { [ it.energy, { small: { energy: it.small_energy, maintenance: it.small_maintenance }, big: { energy: it.big_energy, maintenance: it.big_maintenance } } ] }
    )
  end
end
