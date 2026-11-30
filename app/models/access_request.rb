# Convoy App › Request Access (Home card of an account made on the Work tab with nothing linked): the person asks their
# company to add them. One row per transport company with a client on the work email's domain (R9; Convoy OS reads its
# own rows), or one row routed to Convoy as a Company Lead when none has. The person sees the same either way. Not
# TenantScoped (a lead row has no company); company-side reads filter by company_id.
# == Schema Information
#
# Table name: access_requests
# Database name: primary
#
#  id              :bigint           not null, primary key
#  company_name    :string           not null
#  domain          :string           not null
#  email           :string           not null
#  message         :text
#  name            :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  app_account_id  :bigint           not null
#  client_id       :bigint
#  company_id      :bigint
#  company_lead_id :bigint
#
# Indexes
#
#  index_access_requests_on_app_account_id             (app_account_id)
#  index_access_requests_on_client_id                  (client_id)
#  index_access_requests_on_company_id_and_created_at  (company_id,created_at)
#  index_access_requests_on_company_lead_id            (company_lead_id)
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => cascade
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (company_lead_id => company_leads.id)
#
class AccessRequest < ApplicationRecord
  belongs_to :app_account
  belongs_to :company, optional: true
  belongs_to :client, optional: true
  belongs_to :company_lead, optional: true

  normalizes :company_name, with: ->(v) { v.to_s.squish }
  normalizes :message, with: ->(v) { v.to_s.strip.presence }

  validates :email, :domain, presence: true
  validates :company_name, presence: { message: "Enter your company" }, length: { maximum: 120 }
  validates :message, length: { maximum: 500 }
end
