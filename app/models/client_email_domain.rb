# Staff Access: a work email domain whose staff see a Managed Client's shuttles in the Convoy App. A platform table (Convoy
# Admin approves the rows of every company), so not TenantScoped: company-side reads filter by company_id themselves.
# Flow: the transport company sends it (an email with a single-use link goes to the client's contact at that domain) →
# the contact confirms (or says This Is Not Right → declined) → Convoy Admin approves (live) or declines. Only Live rows
# link staff (ConvoyApp::Links::Match). Remove deletes the row (the audit keeps it). Services: StaffAccess::*.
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
class ClientEmailDomain < ApplicationRecord
  # In the client's history; read without a tenant (Convoy Admin and the confirmation page run outside any company).
  audited associated_with: :audited_client, except: %i[token_digest]

  LINK_TTL = 7.days
  FORMAT = /\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\z/
  STATUS_LABELS = { "sent" => "Waiting for the client to confirm", "confirmed" => "Waiting for Convoy to approve", "live" => "Live",
                    "declined" => "Declined" }.freeze
  DECLINED_BY_CONVOY = "Not confirmed as the client’s domain".freeze
  DECLINED_BY_CLIENT = "Client said this is not right".freeze

  belongs_to :company
  belongs_to :client
  belongs_to :sent_by, class_name: "User", optional: true
  belongs_to :decided_by, class_name: "User", optional: true

  enum :status, { sent: "sent", confirmed: "confirmed", live: "live", declined: "declined" }, validate: true

  normalizes :domain, with: ->(v) { v.to_s.strip.delete_prefix("@").downcase }
  normalizes :contact_email, with: ->(v) { v.to_s.strip.downcase }
  normalizes :contact_name, with: ->(v) { v.to_s.squish }

  validates :domain, presence: { message: "Enter the email domain, for example google.com" }
  validates :domain, format: { with: FORMAT, message: "Enter the email domain, for example google.com" }, allow_blank: true
  validates :contact_name, presence: { message: "Enter the contact person at the client who confirms it" }
  validates :contact_email, presence: { message: "Enter the contact’s email at the domain" }
  validate :domain_allowed
  validate :contact_at_domain

  # Waiting for Convoy first, then the newest sent.
  scope :admin_order, -> { order(Arel.sql("CASE status WHEN 'confirmed' THEN 0 ELSE 1 END"), sent_at: :desc, id: :desc) }

  def self.digest(token) = Digest::SHA256.hexdigest("staff-access:#{token}")

  # The row a confirmation link points to (any status: the page says when it was already answered or has expired).
  def self.for_token(token) = token.present? ? find_by(token_digest: digest(token.to_s)) : nil

  def status_label = STATUS_LABELS[status]

  def audited_client = ActsAsTenant.without_tenant { client }

  # A new link (the old one stops working); returns the plain token for the email. Not saved here.
  def issue_link
    token = SecureRandom.urlsafe_base64(32)
    self.token_digest = self.class.digest(token)
    self.sent_at = Time.current
    token
  end

  def link_expires_at = sent_at + LINK_TTL
  def link_expired? = Time.current > link_expires_at

  private

  def domain_allowed
    errors.add(:domain, "#{domain} is a personal email provider, not a company domain. Enter the company's own domain") if ConvoyApp.free_mail?(domain)
  end

  def contact_at_domain
    return if domain.blank? || contact_email.blank? || errors.include?(:domain)
    return if contact_email.match?(URI::MailTo::EMAIL_REGEXP) && contact_email.end_with?("@#{domain}")

    errors.add(:contact_email, "The contact must have an email at #{domain}, so only someone inside the company can confirm")
  end
end
