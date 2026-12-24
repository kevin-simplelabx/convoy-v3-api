# A person at a client (or at a main contractor's customer, when client_end_customer_id is set): name, role, mobile (E.164)
# and email. The trip form's Main Contractor Contact / Requestor / Point of Contact pickers read them; a trip keeps its own
# text copy, so changing a contact later does not rewrite old trips.
# == Schema Information
#
# Table name: client_contacts
# Database name: primary
#
#  id                     :bigint           not null, primary key
#  discarded_at           :datetime
#  email                  :string
#  name                   :string           not null
#  phone                  :string
#  role                   :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  client_end_customer_id :bigint
#  client_id              :bigint           not null
#  company_id             :bigint           not null
#
# Indexes
#
#  index_client_contacts_on_client_and_customer     (client_id,client_end_customer_id,discarded_at)
#  index_client_contacts_on_client_end_customer_id  (client_end_customer_id) WHERE (client_end_customer_id IS NOT NULL)
#  index_client_contacts_on_company_id              (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (client_end_customer_id => clients.id)
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (company_id => companies.id)
#
class ClientContact < ApplicationRecord
  include TenantScoped
  include Discard::Model
  audited associated_with: :client

  belongs_to :client, inverse_of: :contacts
  belongs_to :client_end_customer, class_name: "Client", optional: true, inverse_of: :end_customer_contacts

  normalizes :name, :role, with: ->(v) { v.to_s.squish.presence }
  normalizes :phone, with: ->(v) { v.blank? ? nil : PhoneNormalizer.call(v) }
  normalizes :email, with: ->(v) { v.to_s.strip.downcase.presence }

  validates :name, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, message: "%{value} is not an email address. Correct it" }, allow_nil: true
  validate :phone_readable
  validate :customer_of_client

  scope :of_customer, lambda { |id|
    case id.to_s
    when "" then all
    when "none" then where(client_end_customer_id: nil)
    else where(client_end_customer_id: id)
    end
  }

  def phone_display = phone && Phonelib.parse(phone).then { |p| p.valid? ? p.international : phone }

  private

  def phone_readable
    errors.add(:phone, "#{phone} is not a valid mobile number. Check the digits and the country code") if phone.present? && !Phonelib.parse(phone).valid?
  end

  def customer_of_client
    errors.add(:client_end_customer, "The End Customer is not one of this client's. Pick one from the list") if client_end_customer && client_end_customer.main_contractor_id != client_id
  end
end
