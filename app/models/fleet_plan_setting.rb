# Plan > Goals and Costs (one row per company, made with its defaults on first use): the revenue target per size band (up to 15
# seats, 16–35, 36 and up; `target_mid` nil = follows `target_big`), the stretch goal as a % above the target, the 7 fixed cost
# lines (fleet_plan_fixed_lines), the energy / maintenance per km by energy type (fleet_plan_rates) and the Use Records switches
# of the per-km lines. The company depot is `companies.depot_address` + `depot_lat` / `depot_lng`.
# == Schema Information
#
# Table name: fleet_plan_settings
# Database name: primary
#
#  id                      :bigint           not null, primary key
#  stretch_pct             :decimal(5, 2)    default(20.0), not null
#  target_big              :decimal(12, 2)   default(10000.0), not null
#  target_mid              :decimal(12, 2)
#  target_small            :decimal(12, 2)   default(7500.0), not null
#  use_records_energy      :boolean          default(TRUE), not null
#  use_records_maintenance :boolean          default(TRUE), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  company_id              :bigint           not null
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
  validates :target_mid, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  # The current company's settings, created with the defaults when missing.
  def self.current
    find_by(company_id: ActsAsTenant.current_tenant.id) || create_defaults!
  rescue ActiveRecord::RecordNotUnique
    find_by!(company_id: ActsAsTenant.current_tenant.id)
  end

  def self.create_defaults!
    transaction do
      create!(company: ActsAsTenant.current_tenant).tap do |s|
        FleetPlan::FIXED_DEFAULTS.each do |line, d|
          s.fixed_lines.create!(company_id: s.company_id, line:, s_amount: d[:s], m_amount: d[:m], b_amount: d[:b], use_records: FleetPlan::LINES.dig(line, :records))
        end
        FleetPlan::RATE_DEFAULTS.each do |energy, d|
          s.rates.create!(company_id: s.company_id, energy:, **FleetPlan::SIZES.flat_map { |z| %i[energy maintenance].map { |k| [ :"#{z}_#{k}", d[z][k] ] } }.to_h)
        end
      end
    end
  end

  def config
    FleetPlan::Config.new(
      target_small:, target_mid:, target_big:, stretch_pct:, use_records_energy:, use_records_maintenance:,
      fixed: fixed_lines.to_h { [ it.line, { s: it.s_amount, m: it.m_amount, b: it.b_amount, use_records: it.use_records } ] },
      shared: shared_costs.select { it.amount.positive? }.map { { id: it.id, name: it.name, amount: it.amount } },
      rates: rates.to_h { |r| [ r.energy, FleetPlan::SIZES.to_h { [ it, { energy: r[:"#{it}_energy"], maintenance: r[:"#{it}_maintenance"] } ] } ] }
    )
  end
end
