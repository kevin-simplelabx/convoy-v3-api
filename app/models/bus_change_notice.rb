# A notice about a bus change on a fixed (recurring) trip (V4-E1), made when a Scheduler move puts runs on another bus (and,
# from V4-F3, when a Plan draft is applied). Status: pending (to send: at `send_at` = Send Later, or with no send_at = Keep
# Pending, sent by Convoy 1 hour before the first changed run), sent (By Admin: Send Now / Send / Send Later), auto (by Convoy:
# a Keep Pending one at 1 hour), not_sent (Don't Send by decided_by, or closed by Convoy with closed_reason changed_again |
# moved_back | run_over).
# Delivery (BusChangeNotices::Deliver): driver bell + push, Convoy App alert + push to riders; parents (School Run) and the
# client are recorded only. Written only by BusChangeNotices services.
# == Schema Information
#
# Table name: bus_change_notices
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  accounts_told       :integer          default(0), not null
#  audience            :string           default([]), not null, is an Array
#  closed_reason       :string
#  decided_at          :timestamptz
#  drivers_told        :integer          default(0), not null
#  effective_from      :date             not null
#  first_run_at        :timestamptz      not null
#  message             :text             not null
#  occurrence_date     :date
#  occurrence_ids      :bigint           default([]), not null, is an Array
#  scope               :string           default("one"), not null
#  send_at             :timestamptz
#  sent_at             :timestamptz
#  source              :string           default("scheduler"), not null
#  status              :string           default("pending"), not null
#  title               :string           not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  company_id          :bigint           not null
#  created_by_id       :bigint
#  decided_by_id       :bigint
#  fleet_plan_draft_id :bigint
#  from_vehicle_id     :bigint
#  school_route_id     :bigint
#  to_vehicle_id       :bigint
#  trip_id             :bigint
#
# Indexes
#
#  idx_on_company_id_status_first_run_at_ac05592ff3  (company_id,status,first_run_at)
#  index_bus_change_notices_on_fleet_plan_draft_id   (fleet_plan_draft_id) WHERE (fleet_plan_draft_id IS NOT NULL)
#  index_bus_change_notices_on_school_route_id       (school_route_id)
#  index_bus_change_notices_on_trip_id               (trip_id)
#  index_bus_change_notices_pending_due              (first_run_at) WHERE ((status)::text = 'pending'::text)
#  index_bus_change_notices_pending_send_at          (send_at) WHERE (((status)::text = 'pending'::text) AND (send_at IS NOT NULL))
#  index_bus_change_notices_sent_by_trip             (trip_id,effective_from) WHERE ((status)::text = ANY (ARRAY[('sent'::character varying)::text, ('auto'::character varying)::text]))
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (decided_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (fleet_plan_draft_id => fleet_plan_drafts.id) ON DELETE => nullify
#  fk_rails_...  (from_vehicle_id => vehicles.id) ON DELETE => nullify
#  fk_rails_...  (school_route_id => school_routes.id)
#  fk_rails_...  (to_vehicle_id => vehicles.id) ON DELETE => nullify
#  fk_rails_...  (trip_id => trips.id)
#
class BusChangeNotice < ApplicationRecord
  include TenantScoped
  audited

  SOURCES = %w[scheduler plan].freeze
  STATUSES = %w[pending sent auto not_sent].freeze
  AUDIENCES = %w[driver riders parents client].freeze
  SENT = %w[sent auto].freeze

  belongs_to :trip, optional: true
  belongs_to :school_route, optional: true
  belongs_to :from_vehicle, class_name: "Vehicle", optional: true
  belongs_to :to_vehicle, class_name: "Vehicle", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  # Written by a Plan apply / approval (V4-F3).
  belongs_to :fleet_plan_draft, optional: true
  belongs_to :decided_by, class_name: "User", optional: true

  validates :source, inclusion: { in: SOURCES }
  validates :status, inclusion: { in: STATUSES }
  validates :scope, inclusion: { in: %w[one later] }
  validates :first_run_at, :effective_from, :title, :message, presence: true
  validate { errors.add(:audience, "Pick who gets the notice from the list") unless (audience - AUDIENCES).empty? }

  scope :pending, -> { where(status: "pending") }
  scope :sent, -> { where(status: SENT) }
  # Lists and the bell show no notice of a deleted trip (a pending one is closed as run_over when due: its runs are gone).
  scope :listed, -> { where(trip_id: nil).or(where(trip_id: Trip.kept.select(:id))) }

  def pending? = status == "pending"
  def sent? = SENT.include?(status)

  # Can still be sent or delayed by the office: pending, or Don't Send while the first run has not started.
  def sendable?(now = Time.current) = pending? || (status == "not_sent" && closed_reason.nil? && first_run_at > now)
end
