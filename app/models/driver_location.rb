# The driver's latest position while on shift (Driver app, R16): one row per driver, overwritten by each report, no
# history. company = the company the
# position was reported under (the membership picked on the phone); Live Map shows the driver to that company only, when the
# driver has no vehicle (V4-A4). device_status moving / parked / weak (V5-D2); on read the ring follows the driver's Driver app
# report like a bus driven with the app (LiveMap::DeviceStatus.ring, V6-B2: Location Off, Offline after 10 min with no position
# or status message). Written only by DriverApp::Shift (and cleared by DriverApp::PickMembership).
# == Schema Information
#
# Table name: driver_locations
# Database name: primary
#
#  id                :bigint           not null, primary key
#  accuracy_m        :float
#  approximate       :boolean          default(FALSE), not null
#  device_status     :string           default("parked"), not null
#  gps_signal        :string
#  heading           :integer
#  lat               :float            not null
#  lng               :float            not null
#  mock              :boolean          default(FALSE), not null
#  recorded_at       :timestamptz      not null
#  speed_kmh         :float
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
