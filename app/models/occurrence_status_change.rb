# == Schema Information
#
# Table name: occurrence_status_changes
# Database name: primary
#
#  id                   :bigint           not null, primary key
#  at                   :timestamptz      not null
#  by_client            :boolean          default(FALSE), not null
#  by_name              :string
#  event                :string           not null
#  from_status          :string
#  note                 :text
#  occurrence_date      :date             not null
#  source               :string           not null
#  to_status            :string           not null
#  created_at           :timestamptz      not null
#  by_driver_account_id :bigint
#  by_user_id           :bigint
#  company_id           :bigint           not null
#  occurrence_id        :bigint           not null
#
# Indexes
#
#  index_occurrence_status_changes_on_by_driver_account_id  (by_driver_account_id) WHERE (by_driver_account_id IS NOT NULL)
#  index_occurrence_status_changes_on_by_user_id            (by_user_id) WHERE (by_user_id IS NOT NULL)
#  index_occurrence_status_changes_on_company_id_and_at     (company_id,at)
#  index_occurrence_status_changes_on_run                   (occurrence_id,occurrence_date,at)
#
# Foreign Keys
#
#  fk_rails_...  (by_driver_account_id => driver_accounts.id) ON DELETE => nullify
#  fk_rails_...  (by_user_id => users.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#
# One change of a run's stored status (V8-R2): from, to, the lifecycle event, who (an office user, a driver account, the
# client, or a name), where from and when. Written only by Occurrences::StatusLog; it is the log, so it is not audited.
class OccurrenceStatusChange < ApplicationRecord
  include TenantScoped

  # cancel / restore / force_end / office_done / office_undo / bus_change (a person, drawer or booking); driver_start /
  # driver_skip / driver_force_end (Driver app); miss / complete (OccurrenceCompleteJob).
  EVENTS = %w[cancel restore force_end office_done office_undo bus_change driver_start driver_skip driver_force_end miss complete].freeze
  SOURCES = %w[os driver portal app job link].freeze

  belongs_to :occurrence, class_name: "TripOccurrence", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                          inverse_of: :status_changes
  belongs_to :by_user, class_name: "User", optional: true
  belongs_to :by_driver_account, class_name: "DriverAccount", optional: true

  validates :event, inclusion: { in: EVENTS }
  validates :source, inclusion: { in: SOURCES }
  validates :to_status, :at, presence: true
end
