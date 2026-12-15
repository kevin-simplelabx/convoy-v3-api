# What the driver wrote at a dry run's stop (V4-D2): a note for the next driver and / or why no photo was taken
# (nosafe | blocked | other; a photo taken later clears it). note_used_at = the office added the note to the source stop (V4-D3).
# == Schema Information
#
# Table name: dry_run_stops
# Database name: primary
#
#  id              :bigint           not null, primary key
#  miss_reason     :string
#  note            :text
#  note_used_at    :datetime
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  trip_dry_run_id :bigint           not null
#  trip_stop_id    :bigint           not null
#
# Indexes
#
#  index_dry_run_stops_on_company_id                        (company_id)
#  index_dry_run_stops_on_trip_dry_run_id_and_trip_stop_id  (trip_dry_run_id,trip_stop_id) UNIQUE
#  index_dry_run_stops_on_trip_stop_id                      (trip_stop_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_dry_run_id => trip_dry_runs.id)
#  fk_rails_...  (trip_stop_id => trip_stops.id)
#
class DryRunStop < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip_dry_run

  MISS_REASONS = %w[nosafe blocked other].freeze
  NOTE_MAX = 1000

  belongs_to :trip_dry_run
  belongs_to :stop, class_name: "TripStop", foreign_key: :trip_stop_id

  normalizes :note, with: ->(v) { v.to_s.strip.presence }

  validates :note, length: { maximum: NOTE_MAX }
  validates :miss_reason, inclusion: { in: MISS_REASONS }, allow_nil: true
  validates :trip_stop_id, uniqueness: { scope: :trip_dry_run_id }
end
