# A drive of its own before a trip's first stop or after its last one (V8-R1, prototype `preLegs`): the Standby Area
# (TripStandby), and on a School Run the bus attendant's pick-up (TripAttendantPickup) and drop-off
# (TripAttendantDropoff). One row per kind per trip (STI on `kind`); the order of the legs before the stops is
# `position`. `at`: `stop` = no drive of its own (standby / pick-up at the first stop, drop-off at the last one: no place,
# no time), `else` = its own place (PlaceFields). What the driver records on a run is an OccurrenceLegEvent; the legs of a
# run are worked out by Occurrences::Legs.
# == Schema Information
#
# Table name: trip_legs
# Database name: primary
#
#  id               :bigint           not null, primary key
#  address          :text
#  address_by_hand  :boolean          default(FALSE), not null
#  at               :string           default("else"), not null
#  attendant_name   :string
#  attendant_note   :text
#  attendant_phone  :string
#  kind             :string           not null
#  lat              :decimal(10, 7)
#  lng              :decimal(10, 7)
#  minutes          :integer
#  name             :string
#  note             :text
#  notes_split      :boolean          default(FALSE), not null
#  place_address    :text
#  place_lat        :decimal(10, 7)
#  place_lng        :decimal(10, 7)
#  place_name       :string
#  position         :integer          default(0), not null
#  street_view_url  :string
#  time             :integer
#  time_estimated   :integer
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  attendant_id     :bigint
#  company_id       :bigint           not null
#  trip_id          :bigint           not null
#  trip_revision_id :bigint           not null
#
# Indexes
#
#  index_trip_legs_on_attendant_id               (attendant_id) WHERE (attendant_id IS NOT NULL)
#  index_trip_legs_on_company_id                 (company_id)
#  index_trip_legs_on_trip_id                    (trip_id)
#  index_trip_legs_on_trip_revision_id           (trip_revision_id)
#  index_trip_legs_on_trip_revision_id_and_kind  (trip_revision_id,kind) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (attendant_id => attendants.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_id => trips.id) ON DELETE => cascade
#  fk_rails_...  (trip_revision_id => trip_revisions.id)
#
class TripLeg < ApplicationRecord
  include TenantScoped
  include TripShapeRow
  include PlaceFields
  include MinuteTime
  audited associated_with: :trip

  KINDS = { "standby" => "TripStandby", "attendant_pickup" => "TripAttendantPickup", "attendant_dropoff" => "TripAttendantDropoff" }.freeze
  ATS = %w[stop else].freeze
  MAX_PHOTOS = 3

  self.inheritance_column = "kind"

  # STI keyed by the short kind ("standby"), not the class name.
  def self.sti_name = KINDS.key(name)
  def self.sti_class_for(type_name) = KINDS.fetch(type_name) { raise ActiveRecord::SubclassNotFound, "Unknown trip leg #{type_name}" }.constantize

  has_attachments :photos, role: "photo", profile: :image, index_errors: :nested_attributes_order
  accepts_nested_attributes_for :photos, allow_destroy: true

  minute_time :time, :time_estimated
  normalizes :street_view_url, with: -> { it.presence }

  validates :at, inclusion: { in: ATS }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate { errors.add(:photos, :too_many, message: "#{label} takes up to #{MAX_PHOTOS} photos. Remove one and save again") if photos.to_a.count { !it.marked_for_destruction? } > MAX_PHOTOS }

  # before: driven between Start and the first stop; after: after the last stop.
  def side = "before"
  def before? = side == "before"
  def at_stop? = at == "stop"
  def label = "This place"
end
