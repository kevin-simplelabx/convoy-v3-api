# Pick Up Bus Attendant on a School Run (V8-D3; a leg before the first stop): at the first stop or somewhere else, with
# an optional time. Its order against the standby is the trip's `before_order` (positions).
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
class TripAttendantPickup < TripAttendantLeg
  def title = "Pick Up Bus Attendant"
  def verb = "picks up"
  def at_stop_label = "At the First Stop"
  def label = "The bus attendant's pick-up"
end
