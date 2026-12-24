# HR > Drivers > Pay Rate Override: from starts_on to ends_on, the driver's jobs are paid `as` a vehicle type (every trip and
# disposal hour at that type's rate) or at `min` (the bus on the job, but never below that type's rate). A reason is
# required (Other needs a note), except on `legacy` rows copied from the old driver vehicle types ("No reason given").
# == Schema Information
#
# Table name: driver_pay_rate_overrides
# Database name: primary
#
#  id              :bigint           not null, primary key
#  ends_on         :date
#  legacy          :boolean          default(FALSE), not null
#  mode            :string           default("as"), not null
#  note            :text
#  reason          :string
#  set_at          :datetime
#  starts_on       :date             not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  driver_id       :bigint           not null
#  set_by_id       :bigint
#  vehicle_type_id :bigint           not null
#
# Indexes
#
#  index_driver_pay_rate_overrides_on_company_id               (company_id)
#  index_driver_pay_rate_overrides_on_driver_id_and_starts_on  (driver_id,starts_on) UNIQUE
#  index_driver_pay_rate_overrides_on_set_by_id                (set_by_id)
#  index_driver_pay_rate_overrides_on_vehicle_type_id          (vehicle_type_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_id => drivers.id)
#  fk_rails_...  (set_by_id => users.id)
#  fk_rails_...  (vehicle_type_id => vehicle_types.id)
#
class DriverPayRateOverride < ApplicationRecord
  include DatedAssignment

  MODES = %w[as min].freeze
  REASONS = { "shop" => "Bus in the workshop", "swap" => "Bus swapped by the office", "relief" => "Relief or standby driver",
              "grade" => "Agreed pay grade", "other" => "Other" }.freeze

  belongs_to :vehicle_type

  normalizes :note, with: ->(v) { v.to_s.strip.presence }
  normalizes :reason, with: ->(v) { v.to_s.strip.presence }

  validates :mode, inclusion: { in: MODES, message: "Pick how the rate applies: as it is or as a minimum" }
  validates :reason, inclusion: { in: REASONS.keys, message: "Pick the reason from the list: #{REASONS.keys.join(', ')}" }, allow_nil: true
  validates :reason, presence: { message: "Pick why this driver has a different rate, so others can see the reason" }, unless: :legacy_without_reason?
  validates :note, presence: { message: "Write the note. The reason is Other, so say what it is" }, if: -> { reason == "other" }
  validates :note, length: { maximum: 500 }

  def at_least? = mode == "min"

  # A legacy row may stay without a reason; once one is saved it can be changed, not cleared.
  def legacy_without_reason? = legacy? && reason_in_database.nil?
  def reason_label = REASONS[reason]

  # End Now: only a row that has started and not ended (an upcoming one is edited or removed instead).
  def can_end_now?(today = Date.current) = starts_on <= today && !ended?(today)

  # End Now: the override stops after yesterday; one that starts today or later still applies on its start day.
  def end_now!(user, today = Date.current)
    update!(ends_on: [ starts_on, today - 1 ].max, set_by: user, set_at: Time.current)
  end
end
