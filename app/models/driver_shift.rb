# == Schema Information
#
# Table name: driver_shifts
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  end_source            :string
#  ended_at              :timestamptz
#  start_occurrence_date :date
#  start_source          :string
#  started_at            :timestamptz
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  driver_account_id     :bigint           not null
#  end_event_id          :string
#  start_company_id      :bigint
#  start_event_id        :string
#  start_occurrence_id   :bigint
#
# Indexes
#
#  index_driver_shifts_on_driver_account_id_and_end_event_id    (driver_account_id,end_event_id) UNIQUE WHERE (end_event_id IS NOT NULL)
#  index_driver_shifts_on_driver_account_id_and_start_event_id  (driver_account_id,start_event_id) UNIQUE WHERE (start_event_id IS NOT NULL)
#  index_driver_shifts_on_driver_account_id_and_started_at      (driver_account_id,started_at)
#  index_driver_shifts_on_start_company_id                      (start_company_id)
#  index_driver_shifts_one_open                                 (driver_account_id) UNIQUE WHERE (ended_at IS NULL)
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#  fk_rails_...  (start_company_id => companies.id) ON DELETE => nullify
#
# One On Shift … Off Shift period of a driver (Driver app, V5-A1): platform-wide, like the account (each company sees the
# periods from the day the driver joined it). ended_at null = on shift now (one open per account); started_at null = an
# Off with no On before it in the log. Written only by DriverApp::Shift; days and hours: Shifts::Days.
class DriverShift < ApplicationRecord
  SOURCES = %w[manual trip_start disposal_start reminder].freeze

  belongs_to :driver_account
  belongs_to :start_company, class_name: "Company", optional: true

  scope :open, -> { where(ended_at: nil) }
  scope :logged, -> { where.not(started_at: nil) }

  validates :start_source, inclusion: { in: SOURCES }, allow_nil: true
  validates :end_source, inclusion: { in: SOURCES }, allow_nil: true

  def open? = ended_at.nil?

  # The time of its latest change: the end once closed.
  def changed_at = ended_at || started_at
end
