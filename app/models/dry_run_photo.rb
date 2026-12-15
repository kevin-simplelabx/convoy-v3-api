# The photo the driver took at a dry run's stop (V4-D2): one per stop, a retake replaces the file. used_at = the office
# copied it to the source trip's stop (V4-D3).
# == Schema Information
#
# Table name: dry_run_photos
# Database name: primary
#
#  id              :bigint           not null, primary key
#  photo           :string           not null
#  taken_at        :datetime         not null
#  used_at         :datetime
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  trip_dry_run_id :bigint           not null
#  trip_stop_id    :bigint           not null
#
# Indexes
#
#  index_dry_run_photos_on_company_id                        (company_id)
#  index_dry_run_photos_on_trip_dry_run_id_and_trip_stop_id  (trip_dry_run_id,trip_stop_id) UNIQUE
#  index_dry_run_photos_on_trip_stop_id                      (trip_stop_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_dry_run_id => trip_dry_runs.id)
#  fk_rails_...  (trip_stop_id => trip_stops.id)
#
class DryRunPhoto < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip_dry_run

  mount_uploader :photo, ImageUploader

  belongs_to :trip_dry_run
  belongs_to :stop, class_name: "TripStop", foreign_key: :trip_stop_id

  validates :photo, :taken_at, presence: true
  validates :trip_stop_id, uniqueness: { scope: :trip_dry_run_id }
end
