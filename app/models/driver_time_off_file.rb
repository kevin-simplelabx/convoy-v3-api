# A file kept with a driver's time off (V5-B1): a doctor's letter or leave form, image or PDF, up to 5 MB, up to 5 per record.
# == Schema Information
#
# Table name: driver_time_off_files
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  file               :string           not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_id         :bigint           not null
#  driver_time_off_id :bigint           not null
#  uploaded_by_id     :bigint
#
# Indexes
#
#  index_driver_time_off_files_on_company_id          (company_id)
#  index_driver_time_off_files_on_driver_time_off_id  (driver_time_off_id)
#  index_driver_time_off_files_on_uploaded_by_id      (uploaded_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_time_off_id => driver_time_offs.id) ON DELETE => cascade
#  fk_rails_...  (uploaded_by_id => users.id) ON DELETE => nullify
#
class DriverTimeOffFile < ApplicationRecord
  include TenantScoped
  audited associated_with: :time_off

  mount_uploader :file, TimeOffFileUploader

  belongs_to :time_off, class_name: "DriverTimeOff", foreign_key: :driver_time_off_id, inverse_of: :files, counter_cache: :files_count
  belongs_to :uploaded_by, class_name: "User", optional: true

  validates :file, presence: true
  validate :within_limit, on: :create

  private

  def within_limit
    return if time_off.nil? || time_off.files.where.not(id: nil).count < DriverTimeOff::MAX_FILES

    errors.add(:base, "Up to #{DriverTimeOff::MAX_FILES} files per time off")
  end
end
