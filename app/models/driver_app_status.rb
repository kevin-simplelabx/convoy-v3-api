# The Driver app's latest status message (V6-B1): shift, why location may be missing and the phone's permissions. One row per
# driver account, overwritten, no history. reported_at = the phone's `at` (an older message never overwrites a newer one);
# received_at = when the server last heard from the phone (any message, even an ignored old one): with the last position it
# decides "the phone is alive" for the driver and the bus (V6-B2). loc_since = when `loc` last changed. Written only by
# DriverApp::ReportStatus.
# loc: ok | perm (no location permission) | bg (only while using the app) | svc (phone Location off) | signal (no GPS fix) | saver
# (battery saver / optimisation, Android). perm_location: precise | approximate | off.
# == Schema Information
#
# Table name: driver_app_statuses
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  loc                :string           default("ok"), not null
#  loc_since          :timestamptz      not null
#  perm_always        :boolean          default(TRUE), not null
#  perm_battery       :boolean          default(TRUE), not null
#  perm_location      :string           default("precise"), not null
#  perm_notifications :boolean          default(TRUE), not null
#  received_at        :timestamptz      not null
#  reported_at        :timestamptz      not null
#  shift              :boolean          not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  driver_account_id  :bigint           not null
#  driver_phone_id    :bigint
#
# Indexes
#
#  index_driver_app_statuses_on_driver_account_id  (driver_account_id) UNIQUE
#  index_driver_app_statuses_on_driver_phone_id    (driver_phone_id)
#
# Foreign Keys
#
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#  fk_rails_...  (driver_phone_id => driver_phones.id) ON DELETE => nullify
#
class DriverAppStatus < ApplicationRecord
  LOCS = %w[ok perm bg svc signal saver].freeze
  PERM_LOCATIONS = %w[precise approximate off].freeze

  belongs_to :driver_account
  belongs_to :driver_phone, optional: true

  validates :loc, inclusion: { in: LOCS }
  validates :perm_location, inclusion: { in: PERM_LOCATIONS }
end
