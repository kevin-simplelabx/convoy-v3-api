# The usual pick-up or drop-off point of a bus attendant (V8-D1, prototype `pu` / `do`): the same place fields as a stop
# (PlaceFields: name, address, exact pin, picked place, address typed by hand), a Street View link ('' | 'none' | a Google
# Maps link), up to 3 photos (JPG / PNG), and one note for the driver and the attendant or one each (notes_split). Filled
# in on a School Run when the attendant is picked (V8-D3); a change on the trip never changes this row. With no usual
# drop-off, the pick-up point is used (Attendant#usual_point).
# == Schema Information
#
# Table name: attendant_places
# Database name: primary
#
#  id              :bigint           not null, primary key
#  address         :text
#  address_by_hand :boolean          default(FALSE), not null
#  attendant_note  :text
#  lat             :decimal(10, 7)
#  lng             :decimal(10, 7)
#  name            :string
#  note            :text
#  notes_split     :boolean          default(FALSE), not null
#  place_address   :text
#  place_lat       :decimal(10, 7)
#  place_lng       :decimal(10, 7)
#  place_name      :string
#  role            :string           not null
#  street_view_url :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  attendant_id    :bigint           not null
#  company_id      :bigint           not null
#
# Indexes
#
#  index_attendant_places_on_attendant_id_and_role  (attendant_id,role) UNIQUE
#  index_attendant_places_on_company_id             (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (attendant_id => attendants.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#
class AttendantPlace < ApplicationRecord
  include TenantScoped
  include PlaceFields
  audited associated_with: :attendant

  ROLES = %w[pickup dropoff].freeze
  MAX_PHOTOS = 3

  place_notes :note, :attendant_note

  belongs_to :attendant, inverse_of: :places
  has_attachments :photos, role: "photo", profile: :place_photo, index_errors: :nested_attributes_order

  accepts_nested_attributes_for :photos, allow_destroy: true

  normalizes :name, :street_view_url, with: -> { it.strip.presence }

  validates :role, inclusion: { in: ROLES }
  validates :name, presence: { message: ->(place, _) { "Enter the usual #{place.word} point, or leave it out" } }
  validates :street_view_url, length: { maximum: 2000 }, allow_nil: true
  validate { errors.add(:street_view_url, :street_view, message: "The Street View link must be a Google Maps link") if street_view_url.present? && street_view_url != "none" && !street_view_url.match?(StopPoint::STREET_VIEW) }
  validate { errors.add(:photos, :too_many, message: "A #{word} point takes up to #{MAX_PHOTOS} photos. Remove one and save again") if photos.to_a.count { !it.marked_for_destruction? } > MAX_PHOTOS }

  def word = role == "dropoff" ? "drop-off" : "pick-up"
end
