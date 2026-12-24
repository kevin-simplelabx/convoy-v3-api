# A rented own bus: who rents it out, the price a month, the rented period and the agreement file (read by Claude).
# Without an end date the rental runs until it is ended. Vehicle Financials shows it as "Rental (auto)".
# == Schema Information
#
# Table name: vehicle_rentals
# Database name: primary
#
#  id               :bigint           not null, primary key
#  agreement        :string
#  ends_on          :date
#  monthly_price    :decimal(12, 2)   not null
#  rental_company   :string           not null
#  starts_on        :date             not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  company_id       :bigint           not null
#  document_read_id :bigint
#  vehicle_id       :bigint           not null
#
# Indexes
#
#  index_vehicle_rentals_on_company_id        (company_id)
#  index_vehicle_rentals_on_document_read_id  (document_read_id)
#  index_vehicle_rentals_on_vehicle_id        (vehicle_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (document_read_id => document_reads.id)
#  fk_rails_...  (vehicle_id => vehicles.id)
#
class VehicleRental < ApplicationRecord
  include TenantScoped
  audited associated_with: :vehicle

  mount_uploader :agreement, RentalAgreementUploader

  belongs_to :vehicle, inverse_of: :rental
  belongs_to :document_read, optional: true

  normalizes :rental_company, with: ->(v) { v.to_s.squish.presence }

  validates :rental_company, :starts_on, presence: true
  validates :monthly_price, numericality: { greater_than_or_equal_to: 0 }
  validates :ends_on, comparison: { greater_than_or_equal_to: :starts_on, message: "The end date is before the start date. Pick a later end date" }, if: -> { starts_on && ends_on }
  validate :own_bus

  private

  def own_bus
    errors.add(:base, "#{vehicle.plate} is an operator's bus, so it cannot be rented. Only your own buses can be") if vehicle && !vehicle.own?
  end
end
