# == Schema Information
#
# Table name: client_email_domains
# Database name: primary
#
#  id              :bigint           not null, primary key
#  confirmed_at    :datetime
#  contact_email   :string           not null
#  contact_name    :string           not null
#  decided_at      :datetime
#  decided_by_name :string
#  domain          :string           not null
#  reason          :string
#  sent_at         :datetime         not null
#  status          :string           default("sent"), not null
#  token_digest    :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  client_id       :bigint           not null
#  company_id      :bigint           not null
#  decided_by_id   :bigint
#  sent_by_id      :bigint
#
# Indexes
#
#  index_client_email_domains_live                   (domain) WHERE ((status)::text = 'live'::text)
#  index_client_email_domains_on_client_id           (client_id)
#  index_client_email_domains_on_decided_by_id       (decided_by_id)
#  index_client_email_domains_on_sent_by_id          (sent_by_id)
#  index_client_email_domains_on_status_and_sent_at  (status,sent_at)
#  index_client_email_domains_on_token_digest        (token_digest) UNIQUE WHERE (token_digest IS NOT NULL)
#  index_client_email_domains_open                   (company_id,domain) UNIQUE WHERE ((status)::text <> 'declined'::text)
#
# Foreign Keys
#
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (decided_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (sent_by_id => users.id) ON DELETE => nullify
#
FactoryBot.define do
  factory :client_email_domain do
    client
    company_id { client.company_id }
    domain { "acme.com" }
    contact_name { "Grace Lim" }
    contact_email { "grace.lim@#{domain}" }
    sent_at { Time.current }
    status { "sent" }

    trait :confirmed do
      status { "confirmed" }
      confirmed_at { Time.current }
    end

    trait :live do
      status { "live" }
      confirmed_at { Time.current }
      decided_at { Time.current }
      decided_by_name { "Convoy (seed)" }
    end
  end
end
