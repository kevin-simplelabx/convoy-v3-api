# An email a job sent (E13b reminder, E13c statement), kept so it goes out once per record and key
# (the reminder's day, the statement's month). EmailSend.once(...) { send it } sends only the first time.
# == Schema Information
#
# Table name: email_sends
# Database name: primary
#
#  id          :bigint           not null, primary key
#  key         :string           default(""), not null
#  kind        :string           not null
#  record_type :string           not null
#  to          :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  company_id  :bigint           not null
#  record_id   :bigint           not null
#
# Indexes
#
#  index_email_sends_on_company_id  (company_id)
#  index_email_sends_once           (kind,record_type,record_id,key) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#
class EmailSend < ApplicationRecord
  include TenantScoped

  KINDS = %w[school_reminder school_statement].freeze

  belongs_to :record, polymorphic: true

  validates :kind, inclusion: { in: KINDS }
  validates :to, presence: true

  # Yields once per (kind, record, key): later calls find the row and skip. The block sends the email.
  def self.once(kind:, record:, to:, key: "")
    return false if exists?(kind:, record_type: record.class.polymorphic_name, record_id: record.id, key: key.to_s)

    create!(kind:, record:, key: key.to_s, to:)
    yield
    true
  rescue ActiveRecord::RecordNotUnique
    false
  end
end
