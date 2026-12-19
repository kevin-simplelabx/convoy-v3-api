# == Schema Information
#
# Table name: companies
# Database name: primary
#
#  id                        :bigint           not null, primary key
#  accepts_personal_bookings :boolean          default(FALSE), not null
#  activated_at              :timestamptz
#  business_units_enabled    :boolean          default(FALSE), not null
#  code                      :string(6)        not null
#  corporate_shuttle_enabled :boolean          default(TRUE), not null
#  country                   :string           default("SG"), not null
#  country_set_at            :datetime
#  date_format               :string           default("dmy"), not null
#  depot_address             :text
#  depot_lat                 :decimal(10, 7)
#  depot_lng                 :decimal(10, 7)
#  external_vehicle_cap      :integer          default(10), not null
#  logo                      :string
#  name                      :string           not null
#  observed_holidays         :string           default("off"), not null
#  on_time_minutes           :integer          default(5), not null
#  operating_from            :integer          default(300), not null
#  operating_to              :integer          default(1320), not null
#  ops_email                 :string
#  ops_hours                 :string
#  ops_phone                 :string
#  ops_whatsapp              :string
#  pay_visibility            :string           default("live"), not null
#  pickup_grace_minutes      :integer          default(2), not null
#  route_list_import_enabled :boolean          default(TRUE), not null
#  school_run_enabled        :boolean          default(TRUE), not null
#  short_name                :string(12)
#  speed_limit_kmh           :integer          default(80), not null
#  started_empty             :boolean          default(FALSE), not null
#  status                    :string           default("active"), not null
#  stop_photo_auto_driver    :boolean          default(FALSE), not null
#  stop_photo_auto_parent    :boolean          default(FALSE), not null
#  theme_color               :string
#  time_format               :string           default("24"), not null
#  timezone                  :string           default("Asia/Singapore"), not null
#  tour_done_at              :datetime
#  uen                       :string(20)
#  verified_at               :datetime
#  website                   :string
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  country_set_by_id         :bigint
#
# Indexes
#
#  index_companies_on_code               (code) UNIQUE
#  index_companies_on_country_set_by_id  (country_set_by_id)
#  index_companies_on_uen                (uen) UNIQUE WHERE (uen IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (country => regions.code)
#  fk_rails_...  (country_set_by_id => users.id)
#
FactoryBot.define do
  factory :company do
    sequence(:name) { |n| "Transport Co #{n}" }
    sequence(:code) { |n| "C#{n.to_s.rjust(3, '0')}" }
  end
end
