# Keep (V5-B1): the office decided a run that overlaps a driver's time off stays as it is (the driver can still make it).
# Points to the run by identity (occurrence_id, occurrence_date); no FK to the partitioned trip_occurrences.
# == Schema Information
#
# Table name: driver_time_off_keeps
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  occurrence_date    :date             not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_id         :bigint           not null
#  driver_time_off_id :bigint           not null
#  kept_by_id         :bigint
#  occurrence_id      :bigint           not null
#
# Indexes
#
#  index_driver_time_off_keeps_on_company_id  (company_id)
#  index_driver_time_off_keeps_on_kept_by_id  (kept_by_id)
#  index_driver_time_off_keeps_unique         (driver_time_off_id,occurrence_id,occurrence_date) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_time_off_id => driver_time_offs.id) ON DELETE => cascade
#  fk_rails_...  (kept_by_id => users.id) ON DELETE => nullify
#
class DriverTimeOffKeep < ApplicationRecord
  include TenantScoped
  audited associated_with: :time_off

  belongs_to :time_off, class_name: "DriverTimeOff", foreign_key: :driver_time_off_id, inverse_of: :keeps
  belongs_to :kept_by, class_name: "User", optional: true

  validates :occurrence_id, :occurrence_date, presence: true
end
