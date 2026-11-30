# The driver's latest position while on shift (Driver app, R16): one row per driver, overwritten by each report, no
# history. still_here_at = the last "still here" signal (the phone stayed put, no new position). Convoy OS shows nothing
# from it (Q3). Written only by DriverApp::Shift.
# == Schema Information
#
# Table name: driver_locations
# Database name: primary
#
#  id                :bigint           not null, primary key
#  gps_signal        :string
#  lat               :float            not null
#  lng               :float            not null
#  recorded_at       :timestamptz      not null
#  still_here_at     :timestamptz
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  driver_account_id :bigint           not null
#
# Indexes
#
#  index_driver_locations_on_driver_account_id  (driver_account_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#
class DriverLocation < ApplicationRecord
  belongs_to :driver_account
end
