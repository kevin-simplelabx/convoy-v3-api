# == Schema Information
#
# Table name: trip_standbys
# Database name: primary
#
#  id              :bigint           not null, primary key
#  address         :text
#  lat             :decimal(10, 7)
#  lng             :decimal(10, 7)
#  location        :string
#  minutes         :integer          default(10), not null
#  note            :text
#  same            :boolean          default(FALSE), not null
#  street_view_url :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  trip_id         :bigint           not null
#
# Indexes
#
#  index_trip_standbys_on_company_id  (company_id)
#  index_trip_standbys_on_trip_id     (trip_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_id => trips.id)
#
# Standby Area: where the bus waits before the first pick-up, and how many minutes before it reports there. `same` = At
# the First Pick-up Point (27/11/2026): only the minutes, no place; the bus reports at the first pick-up point itself.
# Per run (shuttle ticks, report time, the 20 m rule): Occurrences::Standby.
class TripStandby < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip

  PLACE = %w[location lat lng address note street_view_url].freeze

  belongs_to :trip, inverse_of: :standby
  has_many :photos, -> { order(:position) }, class_name: "TripStandbyPhoto", dependent: :destroy, inverse_of: :standby

  accepts_nested_attributes_for :photos, allow_destroy: true

  before_validation :drop_place, if: :same?

  validates :location, presence: true, unless: :same? # the form's wording: Trips::Save
  validates :minutes, numericality: { only_integer: true, in: 0..600 }
  validate { errors.add(:photos, "can be up to 3") if photos.to_a.count { !it.marked_for_destruction? } > 3 }

  # Report by: the first pick-up time minus the standby minutes.
  def report_time = trip.start_time && (trip.start_time - minutes)

  # The standby counts as the first pick-up point: set so, or its pin is within 20 m of that point ([lat, lng]).
  def at_first_point?(point) = same? || Occurrences::Standby.near?([ lat, lng ], point)

  private

  # At the first pick-up point there is no place: no search text, S pin, details or photos.
  def drop_place
    PLACE.each { self[it] = nil }
    photos.each(&:mark_for_destruction)
  end
end
