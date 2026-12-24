# Send Invoices To: a person on a client's (or a separately billed site's) invoices. To / CC get the invoice email;
# Attention prints the name as Attn on the invoice (an Attention-only person may have no email).
# == Schema Information
#
# Table name: client_billing_contacts
# Database name: primary
#
#  id            :bigint           not null, primary key
#  attention     :boolean          default(FALSE), not null
#  billable_type :string           not null
#  email         :string
#  name          :string
#  position      :integer          default(0), not null
#  send_as       :string           default("to"), not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  billable_id   :bigint           not null
#  company_id    :bigint           not null
#
# Indexes
#
#  index_client_billing_contacts_on_billable    (billable_type,billable_id)
#  index_client_billing_contacts_on_company_id  (company_id)
#  index_client_billing_contacts_unique_email   (billable_type,billable_id,email) UNIQUE WHERE (email IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#
class ClientBillingContact < ApplicationRecord
  include TenantScoped
  audited

  MAX = 6

  belongs_to :billable, polymorphic: true

  enum :send_as, { to: "to", cc: "cc" }, prefix: :send, validate: true

  normalizes :name, with: ->(v) { v.to_s.squish.presence }
  normalizes :email, with: ->(v) { v.to_s.strip.downcase.presence }

  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, message: "%{value} is not an email address. Correct it" }, allow_nil: true
  validates :email, presence: { message: "Enter the email of this billing contact, or tick Attention" }, unless: :attention?
  validates :name, presence: { message: "Enter the name of the person under Attention" }, if: :attention?

  # Send Invoices To starts with the client's contact person and email (To, Attention) while nobody is saved; a later change
  # of the contact never replaces saved people (V8-B6, prototype ciBill).
  def self.start_with_contact!(billable, client)
    return if client.email.blank? || billable.billing_contacts.exists?

    billable.billing_contacts.create!(company_id: billable.company_id, name: client.contact_name, email: client.email, send_as: "to",
                                      attention: client.contact_name.present?, position: 0)
  end

  # Send Invoices To saved whole: empty rows dropped, up to MAX people, someone To when anyone has an email.
  def self.replace!(billable, rows)
    rows = Array(rows).map { |r| r.to_h.symbolize_keys }.reject { |r| r[:name].blank? && r[:email].blank? }
    raise ApplicationService::Error.new("Send Invoices To takes up to #{MAX} people. Remove some and save again", field: :billing_contacts) if rows.size > MAX
    if rows.any? { |r| r[:email].present? } && rows.none? { |r| r[:email].present? && r[:send_as].to_s != "cc" }
      raise ApplicationService::Error.new("Set at least one person to To, not only CC, so the invoice has someone to go to", field: :billing_contacts)
    end

    billable.billing_contacts.delete_all
    rows.each_with_index do |r, i|
      billable.billing_contacts.create!(company_id: billable.company_id, name: r[:name], email: r[:email], send_as: r[:send_as].presence || "to",
                                        attention: ActiveModel::Type::Boolean.new.cast(r[:attention]) || false, position: i)
    end
  end
end
