# A fare of a bus request, kept as a log (V9-R8). source office: offered by the company (Accept, Re-offer, a confirmed change);
# app: the fare the parent accepted when sending the request. amount a `unit` (month / term), base = what Bus Fares said then,
# different_stops = the rule used for two places (nil with one place), from_on = the date it starts, answer_by = the end of
# the offer (a new request). cca_amount = the part of amount that is the CCA bus per billing period (0 = not part of it, nil = not
# recorded, offers before 2026-12-29). The parent's answer: accepted (amount, when, the app account) or declined.
# == Schema Information
#
# Table name: bus_request_fare_offers
# Database name: primary
#
#  id                         :bigint           not null, primary key
#  accepted_amount            :decimal(12, 2)
#  accepted_at                :timestamptz
#  amount                     :decimal(12, 2)   not null
#  answer_by                  :timestamptz
#  base                       :decimal(12, 2)
#  cca_amount                 :decimal(12, 2)
#  declined_at                :timestamptz
#  different_stops            :string
#  from_on                    :date
#  note                       :text
#  offered_at                 :timestamptz      not null
#  reason                     :text
#  source                     :string           default("office"), not null
#  unit                       :string
#  created_at                 :datetime         not null
#  updated_at                 :datetime         not null
#  accepted_by_app_account_id :bigint
#  bus_request_id             :bigint           not null
#  company_id                 :bigint           not null
#  offered_by_id              :bigint
#
# Indexes
#
#  index_bus_request_fare_offers_on_accepted_by_app_account_id  (accepted_by_app_account_id)
#  index_bus_request_fare_offers_on_bus_request_id_and_id       (bus_request_id,id)
#  index_bus_request_fare_offers_on_company_id                  (company_id)
#  index_bus_request_fare_offers_on_offered_by_id               (offered_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (accepted_by_app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (bus_request_id => bus_requests.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (offered_by_id => users.id) ON DELETE => nullify
#
class BusRequestFareOffer < ApplicationRecord
  include TenantScoped
  audited associated_with: :bus_request

  SOURCES = %w[office app].freeze

  belongs_to :bus_request, inverse_of: :fare_offers
  belongs_to :offered_by, class_name: "User", optional: true
  belongs_to :accepted_by_app_account, class_name: "AppAccount", optional: true

  validates :source, inclusion: { in: SOURCES }
  validates :amount, numericality: { greater_than: 0 }
  validates :different_stops, inclusion: { in: FareTable::DIFFERENT_STOPS }, allow_nil: true

  def accept!(by: nil, at: Time.current) = update!(accepted_amount: amount, accepted_at: at, accepted_by_app_account: by, declined_at: nil)
  def decline!(at: Time.current) = declined_at || update!(declined_at: at, accepted_at: nil, accepted_amount: nil, accepted_by_app_account: nil)
end
