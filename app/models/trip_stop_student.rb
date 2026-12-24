# == Schema Information
#
# Table name: trip_stop_students
# Database name: primary
#
#  id            :bigint           not null, primary key
#  class_name    :string
#  key           :uuid             not null
#  name          :string           not null
#  note          :text
#  parent_name   :string
#  phone         :string
#  phone2        :string
#  phone2_name   :string
#  position      :integer          default(0), not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  company_id    :bigint           not null
#  trip_party_id :bigint
#  trip_stop_id  :bigint           not null
#
# Indexes
#
#  index_trip_stop_students_on_company_id     (company_id)
#  index_trip_stop_students_on_key            (key)
#  index_trip_stop_students_on_trip_party_id  (trip_party_id) WHERE (trip_party_id IS NOT NULL)
#  index_trip_stop_students_on_trip_stop_id   (trip_stop_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_party_id => trip_parties.id) ON DELETE => nullify
#  fk_rails_...  (trip_stop_id => trip_stops.id)
#
# A student picked up or dropped off at a School Run stop. key stays the same when a new route list is imported.
class TripStopStudent < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip_stop

  include TripSchoolLink

  belongs_to :trip_stop, inverse_of: :students

  normalizes :phone, :phone2, with: PhoneNormalizer::FREE

  validates :name, presence: true

  def school_trip = trip_stop&.trip
end
