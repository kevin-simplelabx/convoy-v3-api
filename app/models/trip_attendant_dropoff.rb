# Drop Off Bus Attendant on a School Run (V8-D3; a leg after the last stop): at the last stop or somewhere else. With no
# time entered, `time_estimated` = the trip's end + the drive from the last stop (Roads; never used to judge the driver
# late). Needed whenever the trip picks the attendant up (Trip validation).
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
class TripAttendantDropoff < TripAttendantLeg
  def side = "after"
  def title = "Drop Off Bus Attendant"
  def verb = "drops off"
  def role_word = "dropoff"
  def at_stop_label = "At the Last Stop"
  def label = "The bus attendant's drop-off"
  def must_stay? = trip&.attendant_pickup.present? && !trip.attendant_pickup.marked_for_destruction?

  # The trip's end + the drive from the last stop's pin to this place, in minutes after midnight; nil when unknown.
  def estimate(last_pin, end_minute)
    return nil if at_stop? || time || pin.nil? || last_pin.nil? || end_minute.nil?

    drive = Roads.legs([ [ last_pin, pin ] ]).first or return nil
    (end_minute + drive[:min].round) % 1440
  end
end
