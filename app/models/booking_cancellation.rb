# The cancellation log of a booking (V3 F1; was booking_cancel_requests): a customer's request to cancel confirmed trips
# (kind request: open, then accepted or declined in Convoy OS), or a cancellation done (kind cancellation): trips not
# confirmed yet cancelled at once for free, Convoy OS cancelling for the client, or a request confirmed with the policy fee,
# a reduced fee or the fee waived (override_reason is internal, never shown to the customer). Scope: the booking, a day or
# one trip; items: each trip with its price, tier and fee. A cancellation keeps what happens to the money: billed after the
# trip (paid_amount nil: fee on the next invoice) or prepaid (refund / refund_full / due). Built by Bookings::Cancel.
# == Schema Information
#
# Table name: booking_cancellations
# Database name: primary
#
#  id                          :bigint           not null, primary key
#  bill_to_name                :string
#  billing                     :string
#  cancelled_at                :datetime
#  cancelled_by_name           :string
#  due_amount                  :decimal(12, 2)   default(0.0), not null
#  fee                         :decimal(12, 2)
#  gst_on                      :boolean          default(FALSE), not null
#  how                         :string
#  kind                        :string           default("request"), not null
#  note                        :text
#  override_at                 :datetime
#  override_kind               :string
#  override_reason             :text
#  paid_amount                 :decimal(12, 2)
#  policy_fee                  :decimal(12, 2)   default(0.0), not null
#  reason                      :text
#  refund_amount               :decimal(12, 2)   default(0.0), not null
#  refund_reference            :string
#  refunded_at                 :datetime
#  requested_at                :datetime         not null
#  requested_by_name           :string           not null
#  resolution_note             :text
#  resolved_at                 :datetime
#  scope                       :string           default("booking"), not null
#  settled_at                  :datetime
#  settled_reference           :string
#  source                      :string           default("os"), not null
#  status                      :string           default("open"), not null
#  value                       :decimal(12, 2)   default(0.0), not null
#  created_at                  :datetime         not null
#  updated_at                  :datetime         not null
#  booking_day_id              :bigint
#  booking_id                  :bigint           not null
#  booking_trip_id             :bigint
#  cancelled_by_app_account_id :bigint
#  cancelled_by_client_user_id :bigint
#  cancelled_by_id             :bigint
#  company_id                  :bigint           not null
#  override_by_id              :bigint
#  refunded_by_id              :bigint
#  request_id                  :bigint
#  requested_by_app_account_id :bigint
#  requested_by_client_user_id :bigint
#  requested_by_id             :bigint
#  resolved_by_id              :bigint
#  settled_by_id               :bigint
#
# Indexes
#
#  index_booking_cancellations_on_booking_day_id               (booking_day_id)
#  index_booking_cancellations_on_booking_id                   (booking_id)
#  index_booking_cancellations_on_booking_trip_id              (booking_trip_id)
#  index_booking_cancellations_on_cancelled_by_app_account_id  (cancelled_by_app_account_id)
#  index_booking_cancellations_on_cancelled_by_client_user_id  (cancelled_by_client_user_id)
#  index_booking_cancellations_on_cancelled_by_id              (cancelled_by_id)
#  index_booking_cancellations_on_company_id                   (company_id)
#  index_booking_cancellations_on_company_id_and_status        (company_id,status)
#  index_booking_cancellations_on_override_by_id               (override_by_id)
#  index_booking_cancellations_on_refunded_by_id               (refunded_by_id)
#  index_booking_cancellations_on_request_id                   (request_id)
#  index_booking_cancellations_on_requested_by_app_account_id  (requested_by_app_account_id)
#  index_booking_cancellations_on_requested_by_client_user_id  (requested_by_client_user_id)
#  index_booking_cancellations_on_requested_by_id              (requested_by_id)
#  index_booking_cancellations_on_resolved_by_id               (resolved_by_id)
#  index_booking_cancellations_on_settled_by_id                (settled_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (booking_day_id => booking_days.id)
#  fk_rails_...  (booking_id => bookings.id)
#  fk_rails_...  (booking_trip_id => booking_trips.id)
#  fk_rails_...  (cancelled_by_app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (cancelled_by_client_user_id => client_users.id)
#  fk_rails_...  (cancelled_by_id => users.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (override_by_id => users.id)
#  fk_rails_...  (refunded_by_id => users.id)
#  fk_rails_...  (request_id => booking_cancellations.id)
#  fk_rails_...  (requested_by_app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (requested_by_client_user_id => client_users.id)
#  fk_rails_...  (requested_by_id => users.id)
#  fk_rails_...  (resolved_by_id => users.id)
#  fk_rails_...  (settled_by_id => users.id)
#
class BookingCancellation < ApplicationRecord
  include TenantScoped
  audited associated_with: :booking

  belongs_to :booking, inverse_of: :cancellations
  belongs_to :booking_trip, optional: true
  belongs_to :booking_day, optional: true
  belongs_to :resolved_by, class_name: "User", optional: true
  belongs_to :override_by, class_name: "User", optional: true
  # Mark Refunded / Mark Received on a prepaid cancellation (V3 F2).
  belongs_to :refunded_by, class_name: "User", optional: true
  belongs_to :settled_by, class_name: "User", optional: true
  belongs_to :request, class_name: "BookingCancellation", optional: true
  has_one :answer, class_name: "BookingCancellation", foreign_key: :request_id, inverse_of: :request, dependent: :nullify
  # Credit note / cancellation fee invoice made for it (V3 F3), and its Invoice Log items (Manual invoicing).
  has_many :documents, -> { order(:id) }, class_name: "ClientInvoice", dependent: :restrict_with_error, inverse_of: :booking_cancellation
  has_many :log_items, class_name: "InvoiceLogItem", dependent: :restrict_with_error
  has_many :items, -> { order(:trip_date, :start_time, :id) }, class_name: "BookingCancellationItem", dependent: :delete_all, inverse_of: :cancellation
  include ActorStamp
  actor_stamp :requested, :cancelled, app_account: true

  enum :kind, { request: "request", cancellation: "cancellation" }, prefix: :is, validate: true
  enum :status, { open: "open", accepted: "accepted", declined: "declined", done: "done" }, validate: true
  enum :scope, { booking: "booking", day: "day", trip: "trip" }, prefix: :for, validate: true
  enum :source, { os: "os", portal: "portal", app: "app", link: "link" }, prefix: :from, validate: true
  enum :how, { phone: "phone", email: "email", whatsapp: "whatsapp", in_person: "in_person" }, prefix: :by, validate: { allow_nil: true }
  enum :override_kind, { waive: "waive", reduce: "reduce" }, prefix: :fee, validate: { allow_nil: true }
  enum :billing, { none: "none", next_invoice: "next_invoice", refund: "refund", refund_full: "refund_full", due: "due" },
       prefix: :billing, validate: { allow_nil: true }

  REASONS = [ "Trip postponed", "Trip called off", "Booked by mistake", "Booking again with changes", "Other reason" ].freeze
  HOW_LABELS = { "phone" => "Phone", "email" => "Email", "whatsapp" => "WhatsApp", "in_person" => "In person" }.freeze
  # link: the public booking link, no sign-in (V8-B2).
  SOURCE_LABELS = { "os" => "the office", "portal" => "Client Portal", "app" => "Convoy App", "link" => "booking link" }.freeze

  # Where it was asked, inside a sentence: "in the office", "in the Client Portal", "on the booking link".
  def self.where_text(source)
    return "on the booking link" if source.to_s == "link"

    label = SOURCE_LABELS[source.to_s]
    "in #{label.start_with?('the ') ? label : "the #{label}"}"
  end

  validates :requested_by_name, :requested_at, presence: true
  validates :booking_trip, presence: true, if: :for_trip?
  validates :booking_day, presence: true, if: :for_day?

  # The booking trips it is about (items recorded with it; a request from before items were kept falls back to the scope).
  def trips
    ids = items.map(&:booking_trip_id)
    if ids.any? then booking.trips.select { ids.include?(it.id) }
    elsif for_trip? then [ booking_trip ]
    elsif for_day? then booking.trips.select { it.booking_day_id == booking_day_id }
    else booking.trips.to_a
    end
  end

  def prepaid? = !paid_amount.nil?
  def fee_type = Cancellations.fee_type(policy_fee, fee.to_d)
end
