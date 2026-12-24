# == Schema Information
#
# Table name: clients
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  billing_address    :text
#  billing_name       :string
#  brand_color        :string
#  brand_logo         :string
#  brand_logo_ratio   :decimal(5, 2)
#  code               :string           not null
#  contact_name       :string
#  discarded_at       :datetime
#  email              :string
#  kind               :string           default("company"), not null
#  managed            :boolean          default(TRUE), not null
#  name               :string           not null
#  on_time_allowance  :integer          default(3), not null
#  pay_day            :integer
#  payment_terms_days :integer
#  payment_timing     :string           not null
#  phone              :string
#  uen                :string
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  app_account_id     :bigint
#  company_id         :bigint           not null
#  main_contractor_id :bigint
#  operator_id        :bigint
#  rate_card_id       :bigint
#
# Indexes
#
#  index_clients_end_customer_name           (main_contractor_id, lower((name)::text)) UNIQUE WHERE ((main_contractor_id IS NOT NULL) AND (discarded_at IS NULL))
#  index_clients_managed_name                (company_id, lower((name)::text)) UNIQUE WHERE (managed AND (discarded_at IS NULL) AND ((kind)::text <> 'individual'::text))
#  index_clients_on_app_account_id           (app_account_id)
#  index_clients_on_company_id               (company_id)
#  index_clients_on_company_id_and_code      (company_id,code) UNIQUE
#  index_clients_on_discarded_at             (discarded_at)
#  index_clients_on_main_contractor_id       (main_contractor_id) WHERE (main_contractor_id IS NOT NULL)
#  index_clients_on_operator_id              (operator_id) WHERE (operator_id IS NOT NULL)
#  index_clients_on_rate_card_id             (rate_card_id)
#  index_clients_one_individual_per_account  (company_id,app_account_id) UNIQUE WHERE ((app_account_id IS NOT NULL) AND (discarded_at IS NULL))
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (main_contractor_id => clients.id)
#  fk_rails_...  (operator_id => operators.id)
#  fk_rails_...  (rate_card_id => rate_cards.id)
#
# A Managed Client: a company, an individual, or a transport company that gives us work (we are the sub-contractor).
# V7-R2: an End Customer (whom a transport-company client serves) is also a row here, with `main_contractor_id` and
# `managed = false` until Add as Client. Lists of clients use `managed` (ClientPolicy::Scope does by default).
class Client < ApplicationRecord
  include TenantScoped
  self.ignored_columns += %w[default_po] # V8-B6: the PO lives on bookings and invoices only
  audited
  has_associated_audits
  include Discard::Model

  has_many :sites, class_name: "ClientSite", dependent: :destroy, inverse_of: :client, index_errors: :nested_attributes_order
  has_many :contacts, -> { kept.order(:name) }, class_name: "ClientContact", dependent: :destroy, inverse_of: :client
  # End Customers: the main contractor's own list (kept rows; a removed one in use is discarded, not deleted).
  belongs_to :main_contractor, class_name: "Client", optional: true, inverse_of: :end_customers
  has_many :end_customers, -> { kept }, class_name: "Client", foreign_key: :main_contractor_id,
           dependent: :restrict_with_error, inverse_of: :main_contractor
  # Rows of the main contractor tagged with this End Customer (client_end_customer_id).
  has_many :end_customer_contacts, class_name: "ClientContact", foreign_key: :client_end_customer_id, dependent: :delete_all, inverse_of: :client_end_customer
  has_many :end_customer_sites, class_name: "ClientSite", foreign_key: :client_end_customer_id, dependent: :nullify, inverse_of: :client_end_customer
  # V7-R1: the trips this client is a party of (client, End Customer or school).
  has_many :trip_parties, dependent: :restrict_with_error, inverse_of: :client
  has_many :end_customer_bookings, class_name: "Booking", foreign_key: :client_end_customer_id, dependent: :restrict_with_error, inverse_of: :client_end_customer
  has_many :pickup_points, class_name: "ClientPickupPoint", dependent: :destroy, inverse_of: :client,
                           index_errors: :nested_attributes_order
  has_many :bookings, dependent: :restrict_with_error
  # Its own cancellation policy (Managed Clients > Cancellation Policy, Own Policy); none = the company's.
  has_one :cancellation_policy, dependent: :destroy
  has_many :trips, dependent: :restrict_with_error
  has_one :school, dependent: :nullify
  has_many :billing_contacts, -> { order(:position, :id) }, class_name: "ClientBillingContact", as: :billable, dependent: :delete_all
  has_many :bookable_vehicle_types, class_name: "ClientBookableVehicleType", dependent: :delete_all
  has_many :users, class_name: "ClientUser", dependent: :restrict_with_error
  has_many :riders, class_name: "ClientRider", dependent: :delete_all, inverse_of: :client
  # Staff Access: work email domains whose staff see this client's shuttles in the Convoy App (Live ones only).
  has_many :email_domains, class_name: "ClientEmailDomain", dependent: :delete_all, inverse_of: :client
  has_many :teams, class_name: "ClientTeam", dependent: :delete_all
  belongs_to :rate_card, optional: true
  # V7-G1 (Q8): a transport-company client's own Managed Operator record, which receives the commission we pay it
  # (Operator Payments source commission) and holds its payment details.
  belongs_to :operator, optional: true, inverse_of: :clients
  has_many :bill_funds, -> { kept.order(:position, :name) }, class_name: "ClientBillFund", inverse_of: :client
  # Convoy App: the person an Individual client was made for (Personal bookings; one per company).
  belongs_to :app_account, optional: true

  # Client Portal › Logo and Colour: the logo (with its width / height for the strip) and a colour line.
  mount_uploader :brand_logo, BrandLogoUploader

  normalizes :phone, with: PhoneNormalizer::FREE

  enum :kind, { company: "company", individual: "individual", transport_company: "transport_company" }, validate: true

  accepts_nested_attributes_for :sites, :pickup_points, allow_destroy: true

  scope :managed, -> { where(managed: true) }

  before_validation :assign_code, on: :create
  before_validation :default_payment_timing, on: :create
  before_validation :clear_pay_day
  normalizes :email, with: ->(v) { v.to_s.strip.downcase.presence }
  normalizes :uen, with: ->(v) { Uen.normalize(v) }
  normalizes :name, with: ->(v) { v.to_s.squish }
  normalizes :billing_name, with: ->(v) { v.to_s.squish.presence }
  normalizes :brand_color, with: ->(v) { v.to_s.strip.upcase.presence }

  # Individuals may share a name (two people called Tan Wei Ming book personally).
  validates :name, presence: true
  validates :name, uniqueness: { scope: :company_id, case_sensitive: false, conditions: -> { kept.managed.where.not(kind: "individual") } },
                   if: -> { managed? && !individual? }
  validates :name, uniqueness: { scope: :main_contractor_id, case_sensitive: false, conditions: -> { kept }, message: "%{value} is already one of this client's End Customers. Nothing was added" },
                   if: :main_contractor_id?
  validates :code, presence: true, uniqueness: { scope: :company_id }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :uen, format: { with: Uen::FORMAT, message: Uen::MESSAGE }, allow_nil: true
  validates :on_time_allowance, numericality: { only_integer: true, in: 0..15 }
  validates :payment_terms_days, numericality: { only_integer: true, in: 0..365 }, allow_nil: true
  validates :payment_timing, inclusion: { in: BookingPayments::TIMINGS.keys, message: "Pick when this client pays: after the trip monthly, after the trip per booking, or before the trip" }
  validates :pay_day, numericality: { only_integer: true, in: 1..31, message: "Enter the usual pay day as a day of the month from 1 to 30, or the last day" }, allow_nil: true
  validates :brand_color, format: { with: /\A#\h{6}\z/, message: "Enter the colour as a hex code like #004F59" }, allow_nil: true
  validate :individual_reachable
  validate :main_contractor_valid, if: -> { main_contractor_id? && will_save_change_to_main_contractor_id? }
  validate :operator_valid, if: -> { operator_id? && will_save_change_to_operator_id? }
  validates :main_contractor, presence: { message: "Pick the main contractor this End Customer belongs to" }, unless: :managed?

  before_save :measure_brand_logo, if: :brand_logo_changed?

  def self.ransackable_attributes(_auth = nil) = %w[name code kind email uen]

  # Invoice terms (days): set on the client, else 0 for individuals ("Due on receipt") and 30 for others.
  def terms_days = payment_terms_days || (individual? ? 0 : 30)

  # The choice a new client starts with (V8-B6): before the trip for individuals, monthly for the others.
  def self.default_payment_timing(kind) = kind.to_s == "individual" ? "before" : "month"

  # Usual Pay Day as a sentence (reference only), nil when none.
  def pay_day_text = BookingPayments.pay_day_text(pay_day)

  # The legal name invoices are billed to (Billing Name in Finance, Legal Name in the Client Portal), else the name.
  def bill_name = billing_name || name

  # Main contractor: the trips we run for them are sub-contracted.
  def main_contractor? = transport_company?

  # A row of a main contractor's End Customer list (managed or not).
  def end_customer? = main_contractor_id.present?

  # Something points to this End Customer, so Remove discards it instead of deleting it.
  def end_customer_in_use? = trip_parties.exists? || end_customer_bookings.exists?

  # What stops Delete Client: trips still running (not deleted, not ended) and bookings still open (waiting or approved).
  def delete_blockers(today = Date.current)
    trips_left = trips.kept.running_on(today).count
    bookings_left = bookings.in_tab("pending", today).count + bookings.in_tab("approved", today).count
    [ (trips_left.positive? ? "#{trips_left} #{'trip'.pluralize(trips_left)} still running" : nil),
      (bookings_left.positive? ? "#{bookings_left} open #{'booking'.pluralize(bookings_left)}" : nil) ].compact
  end

  private

  def default_payment_timing
    self.payment_timing = self.class.default_payment_timing(kind) if payment_timing.blank?
  end

  # Usual Pay Day only goes with After the trip, monthly (changing the way to pay removes it).
  def clear_pay_day
    self.pay_day = nil unless payment_timing == "month"
  end

  def assign_code
    self.code ||= format("CL%05d", CompanySequence.next!(:client_code))
  end

  def measure_brand_logo
    self.brand_logo_ratio = brand_logo.present? ? BrandLogoUploader.ratio(brand_logo) : nil
  end

  def main_contractor_valid
    if main_contractor_id == id || !main_contractor&.main_contractor?
      errors.add(:main_contractor, "The main contractor must be a transport company client. Pick another one")
    end
  end

  def operator_valid
    return errors.add(:operator, "Only a transport company client has an operator for commission. Clear it, or change the client type") unless transport_company?

    errors.add(:operator, "Pick a named operator from Transport Operators to receive the commission") if operator.nil? || operator.discarded? || operator.name_unknown?
  end

  def individual_reachable
    errors.add(:phone, :blank, message: "Enter a mobile or an email: an individual client needs one of them") if individual? && phone.blank? && email.blank?
  end
end
