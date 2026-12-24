# Why a run's time was changed for one date (This Date Only, V5-A2): the office's note, who changed it last and when, and
# up to 5 files. One row per run while its shift_minutes is not 0 (written only by Occurrences::Edit; Trips::MoveTime
# deletes it with the shift). The usual time is the run's usual_start_time (V8-R6).
# == Schema Information
#
# Table name: occurrence_time_changes
# Database name: primary
#
#  id              :bigint           not null, primary key
#  changed_at      :datetime         not null
#  files_count     :integer          default(0), not null
#  note            :text
#  occurrence_date :date             not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  changed_by_id   :bigint
#  company_id      :bigint           not null
#  occurrence_id   :bigint           not null
#
# Indexes
#
#  index_occurrence_time_changes_on_changed_by_id  (changed_by_id)
#  index_occurrence_time_changes_on_company_id     (company_id)
#  index_occurrence_time_changes_on_occurrence     (occurrence_id,occurrence_date) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (changed_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#
class OccurrenceTimeChange < ApplicationRecord
  include TenantScoped
  audited

  MAX_NOTE = 500
  MAX_FILES = 5

  belongs_to :occurrence, class_name: "TripOccurrence", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                          inverse_of: :time_change
  belongs_to :changed_by, class_name: "User", optional: true
  has_attachments :files, profile: :time_change, limit: MAX_FILES, counter: :files_count, limit_message: "Up to #{MAX_FILES} files per time change"

  normalizes :note, with: ->(v) { v.strip.presence }
  validates :changed_at, presence: true
  validates :note, length: { maximum: MAX_NOTE }

  # Deletes the rows of these runs with their files (from storage too).
  def self.clear(occurrences)
    occurrences = Array(occurrences)
    return if occurrences.empty?

    where(occurrence_id: occurrences.map(&:id), occurrence_date: occurrences.map(&:date).uniq).includes(:files).find_each(&:destroy!)
  end
end
