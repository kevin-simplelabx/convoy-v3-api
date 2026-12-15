# The driver's latest position while on shift (Driver app, R16): one row per driver, overwritten by each report, no
# history. still_here_at = the last "still here" signal (the phone stayed put, no new position). company = the company the
# position was reported under (the membership picked on the phone); Live Map shows the driver to that company only, when the
# driver has no vehicle (V4-A4). Written only by DriverApp::Shift (and cleared by DriverApp::PickMembership).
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
#  company_id        :bigint
#  driver_account_id :bigint           not null
#
# Indexes
#
#  index_driver_locations_on_company_id         (company_id)
#  index_driver_locations_on_driver_account_id  (driver_account_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id) ON DELETE => nullify
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#
class DriverLocation < ApplicationRecord
  belongs_to :driver_account
  belongs_to :company, optional: true
end
