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
# Standby Area (a TripLeg, kind standby, V8-R1): where the bus waits before the first pick-up, and how many minutes
# before it reports there. `same` (= `at: stop`) = At the First Pick-up Point (27/11/2026): only the minutes, no place;
# the bus reports at the first pick-up point itself. `location` is the leg's `name`. Per run (shuttle ticks, report time,
# the 20 m rule): Occurrences::Standby.
class TripStandby < TripLeg
  # One note, for the driver (V8-C1).
  place_notes :note
  PLACE = (%w[name note street_view_url] + PlaceFields::WHERE).freeze

  alias_attribute :location, :name
  attribute :minutes, default: 10

  before_validation :drop_place, if: :same?

  validates :location, presence: true, unless: :same? # the form's wording: Trips::Save
  validates :minutes, numericality: { only_integer: true, in: 0..600 }

  def same = at_stop?
  alias same? same
  def same=(value)
    self.at = ActiveModel::Type::Boolean.new.cast(value) ? "stop" : "else"
  end

  def label = "A standby area"

  # Report by: the first pick-up time minus the standby minutes.
  def report_time = trip.start_time && (trip.start_time - minutes)

  # The standby counts as the first pick-up point: set so, or its pin is within 20 m of that point ([lat, lng]).
  def at_first_point?(point) = same? || Occurrences::Standby.near?([ lat, lng ], point)

  private

  # At the first pick-up point there is no place: no search text, S pin, details or photos.
  def drop_place
    PLACE.each { self[it] = nil }
    self.address_by_hand = false
    photos.each(&:mark_for_destruction)
  end
end
