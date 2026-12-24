# == Schema Information
#
# Table name: public_booking_form_vehicle_types
# Database name: primary
#
#  id                     :bigint           not null, primary key
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  company_id             :bigint           not null
#  public_booking_form_id :bigint           not null
#  vehicle_type_id        :bigint           not null
#
# Indexes
#
#  index_public_booking_form_types_unique                      (public_booking_form_id,vehicle_type_id) UNIQUE
#  index_public_booking_form_vehicle_types_on_company_id       (company_id)
#  index_public_booking_form_vehicle_types_on_vehicle_type_id  (vehicle_type_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (public_booking_form_id => public_booking_forms.id) ON DELETE => cascade
#  fk_rails_...  (vehicle_type_id => vehicle_types.id) ON DELETE => cascade
#

# A vehicle type offered on the company's Public Booking Form.
class PublicBookingFormVehicleType < ApplicationRecord
  include TenantScoped
  audited associated_with: :public_booking_form

  belongs_to :public_booking_form, inverse_of: :offered_types
  belongs_to :vehicle_type

  validates :vehicle_type_id, uniqueness: { scope: :public_booking_form_id }
end
