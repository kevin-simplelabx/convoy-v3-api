# A school's bus requirements from Set Up School Bus: the longest ride and the share of seats kept free. New route plans
# of the school start from them while the company has no Route Plans parameters of its own (hard cap = the ride, target
# = 85 % of it at most, seat buffer = free / 100).
# == Schema Information
#
# Table name: school_route_rules
# Database name: primary
#
#  id               :bigint           not null, primary key
#  free_seats_pct   :integer          default(0), not null
#  max_ride_minutes :integer          not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  company_id       :bigint           not null
#  school_id        :bigint           not null
#  updated_by_id    :bigint
#
# Indexes
#
#  index_school_route_rules_on_company_id     (company_id)
#  index_school_route_rules_on_school_id      (school_id) UNIQUE
#  index_school_route_rules_on_updated_by_id  (updated_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (school_id => schools.id) ON DELETE => cascade
#  fk_rails_...  (updated_by_id => users.id) ON DELETE => nullify
#
class SchoolRouteRule < ApplicationRecord
  include TenantScoped
  audited associated_with: :school

  RIDE = 10..180
  FREE = 0..50
  TARGET_SHARE = 0.85

  belongs_to :school
  belongs_to :updated_by, class_name: "User", optional: true

  validates :max_ride_minutes, numericality: { only_integer: true, in: RIDE }
  validates :free_seats_pct, numericality: { only_integer: true, in: FREE }

  # Routing engine parameters (the prototype's schRuleParams); engine_defaults = the engine's own defaults (meta).
  def engine_params(engine_defaults = {})
    headroom = free_seats_pct / 100.0
    target = [ engine_defaults["targetCap"] || 50, (max_ride_minutes * TARGET_SHARE).round ].min
    out = { "hardCap" => max_ride_minutes, "targetCap" => target, "headroom" => headroom }
    types = Array(engine_defaults["types"])
    types.any? ? out.merge("types" => types.map { it.merge("headroom" => headroom) }) : out
  end
end
