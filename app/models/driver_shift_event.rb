# One On Shift / Off Shift change of a driver (Driver app, B1): when it happened on the phone and why. Platform-wide, like
# the account. Written only by DriverApp::Shift; Convoy OS does not show it yet (Q3).
# == Schema Information
#
# Table name: driver_shift_events
# Database name: primary
#
#  id                :bigint           not null, primary key
#  at                :timestamptz      not null
#  on_shift          :boolean          not null
#  source            :string           not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  driver_account_id :bigint           not null
#
# Indexes
#
#  index_driver_shift_events_on_driver_account_id_and_at  (driver_account_id,at)
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#
class DriverShiftEvent < ApplicationRecord
  SOURCES = %w[manual trip_start disposal_start].freeze

  belongs_to :driver_account

  validates :source, inclusion: { in: SOURCES }
end
