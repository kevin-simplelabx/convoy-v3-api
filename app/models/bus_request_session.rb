# What a bus request asks of one session (AM / PM: join a route, move to a new address, leave) and the bus Convoy found
# for it on the plan in use from its date (V9-R7). Written by BusRequests::BusAnswers from RouteFit::MoveCheck; the
# Requests list reads it, so a list never calls the road service. Stale when plan_digest (the routes, riders, seats and
# limits it was worked out on) or request_digest (what the request asks) no longer match.
# picked_* (V9-E2 / E3, BusRequests::Picks) = the bus the request goes on once it is accepted or confirmed: what the office picked,
# else the best one then. The seat is held on it until the route plan has the child; from then it is where the child was
# put. picked_place = the new stop's place in the route (nil when the child joins a stop). A refresh never touches them.
# == Schema Information
#
# Table name: bus_request_sessions
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  answer             :string
#  checked_at         :datetime
#  cost               :decimal(8, 1)
#  current_label      :string
#  joins_stop         :boolean          default(FALSE), not null
#  largest_change     :integer
#  net_minutes        :decimal(6, 1)
#  operation          :string           not null
#  picked_at          :datetime
#  picked_joins_stop  :boolean
#  picked_net_minutes :decimal(6, 1)
#  picked_place       :integer
#  picked_route_label :string
#  picked_stop_name   :string
#  place              :integer
#  plan_digest        :string
#  reason             :string
#  request_digest     :string
#  riders_changed     :integer
#  route_label        :string
#  seats_left         :integer
#  session            :string           not null
#  stop_name          :string
#  stop_time          :integer
#  straight_line_legs :integer          default(0), not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  best_route_id      :bigint
#  bus_request_id     :bigint           not null
#  company_id         :bigint           not null
#  picked_route_id    :bigint
#  plan_id            :bigint
#
# Indexes
#
#  index_bus_request_sessions_on_best_route_id               (best_route_id)
#  index_bus_request_sessions_on_bus_request_id_and_session  (bus_request_id,session) UNIQUE
#  index_bus_request_sessions_on_company_id                  (company_id)
#  index_bus_request_sessions_on_picked_route_id             (picked_route_id)
#  index_bus_request_sessions_on_plan_id                     (plan_id)
#
# Foreign Keys
#
#  fk_rails_...  (best_route_id => school_routes.id) ON DELETE => nullify
#  fk_rails_...  (bus_request_id => bus_requests.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (picked_route_id => school_routes.id) ON DELETE => nullify
#  fk_rails_...  (plan_id => school_plans.id) ON DELETE => nullify
#
class BusRequestSession < ApplicationRecord
  include TenantScoped
  include MinuteTime

  OPERATIONS = %w[join move leave].freeze
  ANSWERS = %w[same_bus other_bus bus_found no_bus seat_freed not_on_route no_plan no_location].freeze

  belongs_to :bus_request, inverse_of: :sessions
  belongs_to :best_route, class_name: "SchoolRoute", optional: true
  belongs_to :picked_route, class_name: "SchoolRoute", optional: true
  belongs_to :plan, class_name: "SchoolPlan", optional: true

  scope :picked, -> { where.not(picked_at: nil) }

  minute_time :stop_time

  validates :session, inclusion: { in: %w[AM PM] }, uniqueness: { scope: :bus_request_id }
  validates :operation, inclusion: { in: OPERATIONS }
  validates :answer, inclusion: { in: ANSWERS }, allow_nil: true

  def picked? = !picked_at.nil?
end
