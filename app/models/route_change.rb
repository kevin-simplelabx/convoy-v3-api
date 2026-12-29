# == Schema Information
#
# Table name: route_changes
# Database name: primary
#
#  id              :bigint           not null, primary key
#  base            :jsonb            not null
#  driver_sent_at  :datetime
#  drivers_told    :integer          default(0), not null
#  families        :integer          default(0), not null
#  from_on         :date             not null
#  one_day         :boolean          default(FALSE), not null
#  others          :string
#  others_base     :jsonb
#  others_mode     :string           default("none"), not null
#  others_sent_at  :datetime
#  others_told     :integer          default(0), not null
#  reminded_at     :datetime
#  source          :string           not null
#  tell_driver_at  :datetime
#  tell_others_at  :datetime
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  bus_request_id  :bigint
#  company_id      :bigint           not null
#  created_by_id   :bigint
#  school_route_id :bigint
#  trip_id         :bigint
#
# Indexes
#
#  index_route_changes_driver_waiting                  (tell_driver_at) WHERE ((driver_sent_at IS NULL) AND (tell_driver_at IS NOT NULL))
#  index_route_changes_on_bus_request_id               (bus_request_id)
#  index_route_changes_on_company_id_and_from_on       (company_id,from_on)
#  index_route_changes_on_created_by_id                (created_by_id)
#  index_route_changes_on_school_route_id_and_from_on  (school_route_id,from_on) WHERE (school_route_id IS NOT NULL)
#  index_route_changes_on_trip_id_and_from_on          (trip_id,from_on) WHERE (trip_id IS NOT NULL)
#  index_route_changes_others_waiting                  (tell_others_at) WHERE ((others_sent_at IS NULL) AND (tell_others_at IS NOT NULL))
#  index_route_changes_to_remind                       (from_on) WHERE ((reminded_at IS NULL) AND (driver_sent_at IS NOT NULL))
#
# Foreign Keys
#
#  fk_rails_...  (bus_request_id => bus_requests.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (school_route_id => school_routes.id) ON DELETE => cascade
#  fk_rails_...  (trip_id => trips.id) ON DELETE => cascade
#
# What changed for the people on a trip or a School Bus route (V9-R3): from when (`from_on`, `one_day`), and who is told when.
# `base` = RouteChanges::Shape before the first edit nobody was told about; `others_base` = as the riders / parents were last told,
# when they heard of it before the driver. driver_sent_at / others_sent_at: told. Written only by RouteChanges services.
class RouteChange < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip, only: %i[from_on one_day tell_driver_at others_mode tell_others_at]

  SOURCES = %w[trip_edit bus_request plan].freeze
  OTHERS = %w[parents riders].freeze
  OTHERS_MODES = %w[now at none].freeze

  belongs_to :trip, optional: true
  belongs_to :school_route, optional: true
  belongs_to :bus_request, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :items, -> { order(:position) }, class_name: "RouteChangeItem", dependent: :delete_all, inverse_of: :route_change
  has_many :trips, -> { order(:id) }, class_name: "RouteChangeTrip", dependent: :delete_all, inverse_of: :route_change

  validates :source, inclusion: { in: SOURCES }
  validates :others, inclusion: { in: OTHERS }, allow_nil: true
  validates :others_mode, inclusion: { in: OTHERS_MODES }
  validates :from_on, presence: true

  scope :driver_waiting, -> { where(driver_sent_at: nil).where.not(tell_driver_at: nil) }
  scope :others_waiting, -> { where(others_sent_at: nil).where.not(tell_others_at: nil) }
  scope :waiting, -> { driver_waiting.or(others_waiting) }
  scope :due, ->(now) { driver_waiting.where(tell_driver_at: ..now).or(others_waiting.where(tell_others_at: ..now)) }
  scope :to_remind, -> { where(reminded_at: nil).where.not(driver_sent_at: nil) }

  # Those a driver may see (V9-D1): sent, or saved while nobody drove the trip (nobody was sent it, whoever drives it later knows
  # nothing). Not one still waiting for its time.
  scope :for_drivers, -> { where("driver_sent_at IS NOT NULL OR tell_driver_at IS NULL") }

  def driver_waiting? = driver_sent_at.nil? && !tell_driver_at.nil?
  def others_waiting? = others_sent_at.nil? && !tell_others_at.nil?
  def due_now?(now = Time.current) = (driver_waiting? && tell_driver_at <= now) || (others_waiting? && tell_others_at <= now)

  # Where its first day may be, when the runs from from_on on are cancelled (RouteChanges::FirstDays).
  def first_day_range = from_on..from_on + RouteChanges::FirstDays::WITHIN

  def title = trip ? trip.title : school_route.title

  # The client the trip or school is for; { id:, name: }, the school's own name when it is no client.
  def client_info
    client = trip ? trip.client : school_route.school.client
    client ? { id: client.id, name: client.name } : { id: nil, name: school_route&.school&.name }
  end

  # The trip as it runs with the change (its latest edit included); nil for a School Bus route.
  def trip_now
    trip&.then { it.on_revision(one_day ? it.revision_on(from_on) : it.revision_in_force(from_on)) }
  end

  def shape_now
    return RouteChanges::Shape.of_route(school_route, from_on) unless trip

    RouteChanges::Shape.of(TripRevision.includes(RouteChanges::Shape::ROWS).find(trip_now.trip_revision.id).trip)
  end

  # What the others were last told, when that is not how the trip was before the first edit.
  def told_base = others_base || base

  # Does it change the trip on this date (its own first date, or a one-off's old date, included)?
  def covers?(date) = (one_day ? date == from_on : date >= from_on) || date.iso8601 == base["date"]
end
