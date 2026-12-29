# What the bus attendant's pick-up and drop-off on a School Run share (V8-D3, legs of V8-R1; prototype `baTrip` /
# `baClean` / `baErr`):
# - the attendant is picked (attendant_id); their name and mobile are kept on the trip as saved, so deleting or editing
#   the attendant never changes a saved trip;
# - `at: stop` (at the first / last stop): no place, time, notes or photos of its own;
# - `at: else`: the place is needed (PlaceFields + Street View + one note for the driver and the attendant or one each,
#   photos ≤ 3); `from_usual: true` fills it from the attendant's usual point (place, notes, Street View, photos);
# - a change here never changes the attendant's profile. Parents, riders and the client never see these places.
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
class TripAttendantLeg < TripLeg
  place_notes :note, :attendant_note

  belongs_to :attendant, optional: true

  attr_reader :from_usual

  before_validation :copy_usual_point, if: :from_usual
  before_validation :keep_attendant_details, if: :will_save_change_to_attendant_id?
  before_validation :drop_place, if: :at_stop?
  validates :attendant_id, presence: { message: ->(leg, _) { "#{leg.title} is on, but nobody is picked. Pick the bus attendant#{', or turn it off' unless leg.must_stay?}" } }
  validates :name, presence: { message: ->(leg, _) { "Enter where the bus #{leg.verb} #{leg.attendant_name.presence || 'the attendant'}, or pick #{leg.at_stop_label}" } }, unless: :at_stop?
  validate { errors.add(:street_view_url, :street_view, message: "The Street View link must be a Google Maps link") if street_view_url.present? && street_view_url != "none" && !street_view_url.match?(StopPoint::STREET_VIEW) }

  # Use the attendant's usual point for this trip (Use Usual Point, or the place filled in when they are picked).
  def from_usual=(value)
    @from_usual = ActiveModel::Type::Boolean.new.cast(value)
  end

  def title = "Bus attendant"
  def verb = "meets"
  def role_word = "pickup"
  def at_stop_label = "the stop"
  def must_stay? = false

  private

  def keep_attendant_details
    return unless attendant

    self.attendant_name = attendant.name
    self.attendant_phone = attendant.phone
  end

  def copy_usual_point
    @from_usual = false
    usual = attendant&.usual_point(role_word) or return
    self.at = "else"
    (%w[name street_view_url note attendant_note notes_split] + PlaceFields::WHERE).each { self[it] = usual[it] }
    photos.each(&:mark_for_destruction)
    usual.photos.each_with_index { |p, i| photos.build(file: p.file.file, position: i) }
  end

  def drop_place
    (%w[name note attendant_note street_view_url time time_estimated] + PlaceFields::WHERE).each { self[it] = nil }
    self.address_by_hand = false
    self.notes_split = false
    photos.each(&:mark_for_destruction)
  end
end
