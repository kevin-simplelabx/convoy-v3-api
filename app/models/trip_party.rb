# == Schema Information
#
# Table name: trip_parties
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  billed                :boolean          default(FALSE), not null
#  charge_no_school_days :boolean          default(TRUE), not null
#  position              :integer          default(0), not null
#  role                  :string           not null
#  share_value           :decimal(12, 2)
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  calendar_id           :bigint
#  client_id             :bigint           not null
#  company_id            :bigint           not null
#  trip_id               :bigint           not null
#
# Indexes
#
#  index_trip_parties_billed_client             (client_id) WHERE billed
#  index_trip_parties_on_calendar_id            (calendar_id) WHERE (calendar_id IS NOT NULL)
#  index_trip_parties_on_client_id              (client_id)
#  index_trip_parties_on_company_id             (company_id)
#  index_trip_parties_on_trip_id_and_client_id  (trip_id,client_id) UNIQUE
#  index_trip_parties_one_client                (trip_id) UNIQUE WHERE ((role)::text = 'client'::text)
#  index_trip_parties_one_end_customer          (trip_id) UNIQUE WHERE ((role)::text = 'end_customer'::text)
#
# Foreign Keys
#
#  fk_rails_...  (calendar_id => calendars.id)
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_id => trips.id)
#
# V7-R1: one party of a trip (a `clients` row) and whether it is billed.
# - client: who gave us the job (the main contractor on a sub-contracted trip); one per trip; its client_id = trips.client_id.
# - end_customer: whom a transport-company client serves (V7-R2 End Customer row, main_contractor_id = trips.client_id); one per trip.
#   Never on a School Run: its schools are `school` rows.
# - school (V7-G2): a school a School Run serves, in order (position). Under us the first school is the trip's client
#   (and must be a Managed Client); under a main contractor each school is one of that company's End Customers.
#   With 2+ schools each has its own calendar_id and charge_no_school_days (one school uses the trip's).
# Billed rows are what Client Invoices bill (ClientInvoices::Billable); with 2+ billed rows share_value is the row's part
# of the Client Price (trips.payer_split_by amount | percent, Trips::PayerSplit). Only the trip writes these rows
# (Trip#sync_parties).
class TripParty < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip

  ROLES = %w[client end_customer school].freeze
  MAIN_ROLES = %w[client school].freeze

  belongs_to :trip, inverse_of: :parties
  belongs_to :client, inverse_of: :trip_parties
  belongs_to :calendar, optional: true

  enum :role, ROLES.index_by(&:itself), validate: true

  scope :billed, -> { where(billed: true) }

  validate :client_managed, if: -> { client && our_client? && will_save_change_to_client_id? }
  validate :end_customer_of_main_contractor, if: -> { client && !our_client? && !client? }
  # V7-G1: an End Customer is billed (Bill To) only once it is a Managed Client (Add as Client); V7-G2: the same for a
  # school under a main contractor (Who Do You Bill?).
  validate :end_customer_billable, if: -> { !our_client? && !client? && billed? && client && (will_save_change_to_billed? || will_save_change_to_client_id?) }
  validate :calendar_ours, if: -> { calendar_id && will_save_change_to_calendar_id? }

  # Is this a client of ours (the client row, or a school of a School Run we run for the schools themselves)?
  def our_client? = client? || (school? && !trip&.subcontracted?)

  private

  def client_managed
    errors.add(:client, "#{client.name} is not in Managed Clients. Add it as a client first, then pick it here") unless client.managed?
  end

  def end_customer_billable
    errors.add(:client, "#{client.name} is not in Managed Clients, so it cannot be invoiced. Add it as a client first") unless client.managed?
  end

  def end_customer_of_main_contractor
    errors.add(:client, school? ? "#{client.name} is not one of this main contractor's schools" : "#{client.name} is not one of this client's End Customers. Pick one from the list") if client.main_contractor_id != trip&.client_id
  end

  def calendar_ours
    errors.add(:calendar, "That school calendar is not one of yours. Pick a calendar from the list") unless Calendar.exists?(id: calendar_id)
  end
end
