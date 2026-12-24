# == Schema Information
#
# Table name: trip_stops
# Database name: primary
#
#  id              :bigint           not null, primary key
#  address         :text
#  address_by_hand :boolean          default(FALSE), not null
#  direction       :integer          default(1), not null
#  driver_note     :text
#  lat             :decimal(10, 7)
#  lng             :decimal(10, 7)
#  name            :string           not null
#  notes_split     :boolean          default(FALSE), not null
#  path_after      :decimal(10, 7)   default([]), not null, is an Array
#  photo_asked     :boolean          default(FALSE), not null
#  place_address   :text
#  place_lat       :decimal(10, 7)
#  place_lng       :decimal(10, 7)
#  place_name      :string
#  position        :integer          not null
#  return_name     :string
#  rider_note      :text
#  scheduled_time  :integer
#  street_view_url :string
#  use             :string           default("both"), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  client_site_id  :bigint
#  company_id      :bigint           not null
#  source_stop_id  :bigint
#  trip_id         :bigint           not null
#  trip_party_id   :bigint
#
# Indexes
#
#  index_trip_stops_on_client_site_id  (client_site_id)
#  index_trip_stops_on_company_id      (company_id)
#  index_trip_stops_on_source_stop_id  (source_stop_id)
#  index_trip_stops_on_trip_id         (trip_id)
#  index_trip_stops_on_trip_party_id   (trip_party_id) WHERE (trip_party_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (client_site_id => client_sites.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (source_stop_id => trip_stops.id) ON DELETE => nullify
#  fk_rails_...  (trip_id => trips.id)
#  fk_rails_...  (trip_party_id => trip_parties.id) ON DELETE => nullify
#
# A point on a trip's route, in order (direction 2 = a shuttle's own return stops).
class TripStop < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip
  include MinuteTime
  include RoutePath
  include TripSchoolLink
  include PlaceFields

  USES = { "pu" => "Pick-up", "do" => "Drop-off", "both" => "Pick-up and Drop-off", "via" => "Waypoint Only" }.freeze
  MAX_PHOTOS = 3

  MAX_RIDER_NOTE = 500

  normalizes :street_view_url, with: -> { it.presence }
  # V5-F1: the note riders and parents see with the stop; V8-C1: the same text as driver_note unless notes_split.
  normalizes :rider_note, with: -> { it.strip.presence }
  place_notes :driver_note, :rider_note

  belongs_to :trip, inverse_of: :stops
  belongs_to :client_site, optional: true
  # A dry run's stop: the trip stop it was copied from (V4-D1).
  belongs_to :source_stop, class_name: "TripStop", optional: true
  has_attachments :photos, role: "photo", profile: :image, index_errors: :nested_attributes_order
  has_many :students, -> { order(:position, :id) }, class_name: "TripStopStudent", dependent: :destroy, inverse_of: :trip_stop,
                      index_errors: :nested_attributes_order

  enum :use, USES.keys.index_by(&:itself), prefix: :use, validate: true
  minute_time :scheduled_time

  accepts_nested_attributes_for :photos, :students, allow_destroy: true

  validate :name_given
  validates :direction, inclusion: { in: [ 1, 2 ] }
  validates :position, presence: true
  validates :rider_note, length: { maximum: MAX_RIDER_NOTE }
  validate :photo_limit

  def waypoint? = use_via?

  RETURN_USE = { "pu" => "do", "do" => "pu" }.freeze

  # The stop as a run of `run_direction` travels it. Outbound stops walked on the way back (no separate return stops) swap
  # pick-up / drop-off and take the return name; own direction 2 stops are as entered.
  def use_in(run_direction) = back_view?(run_direction) ? RETURN_USE.fetch(use, use) : use
  def name_in(run_direction) = back_view?(run_direction) ? return_name.presence || name : name
  # V7-R6: road pins to the next stop as this run travels; none on the way-there stops walked back (the prototype draws a
  # way-back path only when the way back has its own stops).
  def vias_in(run_direction) = back_view?(run_direction) ? [] : vias

  private

  def back_view?(run_direction) = run_direction == 2 && direction == 1

  # An empty stop is named by where it is in the route (prototype schSaveTrip).
  def name_given
    return if name.present?

    errors.add(:name, :blank, message: empty_name_message)
  end

  def empty_name_message
    others = trip ? trip.stops.reject(&:marked_for_destruction?).select { it.direction == direction }.sort_by { it.position.to_i } : []
    at = others.index(self)
    return "Enter the stop name" unless at
    return "Enter the pick-up: stop 1 on the route is empty" if at.zero?
    return "Enter the drop-off: the last stop on the route is empty" if at == others.size - 1

    "Stop #{at + 1} is empty. Enter its name, or remove it"
  end

  def photo_limit
    errors.add(:photos, "A stop takes up to #{MAX_PHOTOS} photos. Remove one and save again") if photos.to_a.count { !it.marked_for_destruction? } > MAX_PHOTOS
  end

  def school_trip = trip
end
