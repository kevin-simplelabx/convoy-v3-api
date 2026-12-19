# A file kept with a one-date time change (V5-A2): image, PDF, .doc or .docx, up to 5 MB, up to 5 per change.
# == Schema Information
#
# Table name: occurrence_time_change_files
# Database name: primary
#
#  id                        :bigint           not null, primary key
#  file                      :string           not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  company_id                :bigint           not null
#  occurrence_time_change_id :bigint           not null
#  uploaded_by_id            :bigint
#
# Indexes
#
#  index_occurrence_time_change_files_on_change_id       (occurrence_time_change_id)
#  index_occurrence_time_change_files_on_company_id      (company_id)
#  index_occurrence_time_change_files_on_uploaded_by_id  (uploaded_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (occurrence_time_change_id => occurrence_time_changes.id) ON DELETE => cascade
#  fk_rails_...  (uploaded_by_id => users.id) ON DELETE => nullify
#
class OccurrenceTimeChangeFile < ApplicationRecord
  include TenantScoped
  audited associated_with: :time_change

  mount_uploader :file, TimeChangeFileUploader

  belongs_to :time_change, class_name: "OccurrenceTimeChange", foreign_key: :occurrence_time_change_id, inverse_of: :files,
                           counter_cache: :files_count
  belongs_to :uploaded_by, class_name: "User", optional: true

  validates :file, presence: true
  validate :within_limit, on: :create

  private

  def within_limit
    return if time_change.nil? || time_change.files.where.not(id: nil).count < OccurrenceTimeChange::MAX_FILES

    errors.add(:base, "Up to #{OccurrenceTimeChange::MAX_FILES} files per time change")
  end
end
