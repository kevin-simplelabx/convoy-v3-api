# == Schema Information
#
# Table name: route_change_trips
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  occurrence_date    :date             not null
#  seen_at            :datetime
#  sent_at            :datetime
#  told_at            :datetime
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_id         :bigint           not null
#  driver_id          :bigint
#  occurrence_id      :bigint           not null
#  operator_driver_id :bigint
#  route_change_id    :bigint           not null
#  told_by_id         :bigint
#
# Indexes
#
#  index_route_change_trips_on_change_and_driver                  (route_change_id,driver_id,operator_driver_id) UNIQUE NULLS NOT DISTINCT
#  index_route_change_trips_on_driver_id                          (driver_id)
#  index_route_change_trips_on_occurrence_id_and_occurrence_date  (occurrence_id,occurrence_date)
#  index_route_change_trips_on_operator_driver_id                 (operator_driver_id)
#  index_route_change_trips_on_told_by_id                         (told_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_id => drivers.id) ON DELETE => cascade
#  fk_rails_...  (operator_driver_id => operator_drivers.id) ON DELETE => cascade
#  fk_rails_...  (route_change_id => route_changes.id) ON DELETE => cascade
#  fk_rails_...  (told_by_id => users.id) ON DELETE => nullify
#
# A changed trip as one driver has it (V9-R3): their first run with the change, when it was sent, Got It in the Driver app (seen_at,
# V9-D1) and Mark as Told by the office (told_at, V9-D2). A driver who takes the run over gets their own row.
class RouteChangeTrip < ApplicationRecord
  include TenantScoped

  belongs_to :route_change, inverse_of: :trips
  belongs_to :driver, optional: true
  belongs_to :operator_driver, optional: true
  belongs_to :told_by, class_name: "User", optional: true

  def member = driver_id ? { driver_id: } : { operator_driver_id: }
  # Got It in the Driver app, or the office called them (Mark as Told).
  def knows? = seen_at.present? || told_at.present?
end
