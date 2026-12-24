# A client's booking: up to 10 days (no more than 10 days apart), up to 10 trips a day, up to 10 vehicles a trip.
# Made on Trips > Bookings for a client who asked (later also from the Client Portal and the Convoy App).
# Each trip is approved, edited or rejected on its own; the booking's tab follows its trips.
# == Schema Information
#
# Table name: bookings
# Database name: primary
#
#  id                        :bigint           not null, primary key
#  code                      :string           not null
#  coordinator_email         :string
#  coordinator_name          :string           not null
#  coordinator_org           :string
#  coordinator_phone         :string
#  cost_centre               :string
#  created_by_name           :string
#  estimate_amount           :decimal(12, 2)   default(0.0), not null
#  follow_up_on              :date
#  link_failed_attempts      :integer          default(0), not null
#  link_locked_until         :timestamptz
#  lock_version              :integer          default(0), not null
#  notes                     :text
#  number                    :string           not null
#  payer                     :string           default("client"), not null
#  payment_terms_days        :integer
#  payment_timing            :string
#  po_number                 :string
#  receipt_address           :text
#  receipt_name              :string
#  receipt_uen               :string
#  service_for               :string
#  source                    :string           default("console"), not null
#  submit_token              :string
#  terms_accepted_at         :datetime
#  title                     :string
#  view_code                 :string           not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  booked_via_client_user_id :bigint
#  client_bill_fund_id       :bigint
#  client_end_customer_id    :bigint
#  client_id                 :bigint
#  client_site_id            :bigint
#  company_id                :bigint           not null
#  copied_from_booking_id    :bigint
#  created_by_app_account_id :bigint
#  created_by_client_user_id :bigint
#  created_by_id             :bigint
#
# Indexes
#
#  index_bookings_on_booked_via_client_user_id    (booked_via_client_user_id)
#  index_bookings_on_client_bill_fund_id          (client_bill_fund_id)
#  index_bookings_on_client_end_customer_id       (client_end_customer_id)
#  index_bookings_on_client_id                    (client_id)
#  index_bookings_on_client_site_id               (client_site_id)
#  index_bookings_on_code                         (code) UNIQUE
#  index_bookings_on_company_id                   (company_id)
#  index_bookings_on_company_id_and_created_at    (company_id,created_at)
#  index_bookings_on_company_id_and_follow_up_on  (company_id,follow_up_on) WHERE (follow_up_on IS NOT NULL)
#  index_bookings_on_company_id_and_number        (company_id,number) UNIQUE
#  index_bookings_on_copied_from_booking_id       (copied_from_booking_id)
#  index_bookings_on_created_by_app_account_id    (created_by_app_account_id)
#  index_bookings_on_created_by_client_user_id    (created_by_client_user_id)
#  index_bookings_on_created_by_id                (created_by_id)
#  index_bookings_on_submit_token                 (submit_token) UNIQUE WHERE (submit_token IS NOT NULL)
#  index_bookings_on_view_code                    (view_code) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (booked_via_client_user_id => client_users.id)
#  fk_rails_...  (client_bill_fund_id => client_bill_funds.id)
#  fk_rails_...  (client_end_customer_id => clients.id)
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (client_site_id => client_sites.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (copied_from_booking_id => bookings.id) ON DELETE => nullify
#  fk_rails_...  (created_by_app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (created_by_client_user_id => client_users.id)
#  fk_rails_...  (created_by_id => users.id)
#
class Booking < ApplicationRecord
  include TenantScoped
  # The booking link's wrong-answer count and lock (V8-B2) are not changes to the booking.
  audited except: %i[link_failed_attempts link_locked_until]

  MAX_DAYS = 10
  MAX_SPAN_DAYS = 10
  MAX_TRIPS_A_DAY = 10
  MAX_ATTACHMENTS = 10
  TABS = %w[pending approved rejected cancelled completed].freeze
  WAITING = %w[pending awaiting_ack awaiting_client].freeze

  # None only on a Public Booking Form request the office has not given a client yet (V7-R8c, CHECK
  # bookings_client_or_public): no approve or cancel until then, only decline.
  belongs_to :client, optional: true
  belongs_to :client_site, optional: true
  belongs_to :client_end_customer, class_name: "Client", optional: true, inverse_of: :end_customer_bookings
  belongs_to :created_by, class_name: "User", optional: true
  # Convoy App: the Bill To fund; the client-user link a Pay Myself booking was made from; Book Again's source.
  belongs_to :bill_fund, class_name: "ClientBillFund", foreign_key: :client_bill_fund_id, optional: true
  belongs_to :booked_via_client_user, class_name: "ClientUser", optional: true
  belongs_to :copied_from, class_name: "Booking", foreign_key: :copied_from_booking_id, optional: true
  include ActorStamp
  actor_stamp :created, app_account: true
  has_many :days, -> { order(:date) }, class_name: "BookingDay", dependent: :destroy, inverse_of: :booking
  has_many :trips, -> { order(:id) }, class_name: "BookingTrip", dependent: :destroy, inverse_of: :booking
  has_attachments :attachments, profile: :document, limit: MAX_ATTACHMENTS,
                                limit_message: "A booking takes up to #{MAX_ATTACHMENTS} files. Remove one, then add this file"
  # Cancellation log (requests and cancellations done) and the policy copied when it was submitted (V3 F1).
  has_many :cancellations, -> { order(:requested_at, :id) }, class_name: "BookingCancellation", dependent: :destroy, inverse_of: :booking
  has_one :cancellation_policy, dependent: :destroy
  has_many :events, class_name: "BookingEvent", dependent: :delete_all, inverse_of: :booking
  has_one :approval, class_name: "BookingApproval", dependent: :destroy, inverse_of: :booking
  has_many :change_replies, -> { order(:created_at) }, class_name: "BookingChangeReply", dependent: :destroy, inverse_of: :booking
  has_many :payments, -> { order(:paid_at, :id) }, class_name: "BookingPayment", dependent: :restrict_with_error, inverse_of: :booking
  # Invoices made for the booking (V3 F2): pay before the trip (Issue Invoice, Invoice Extra Trips) or Invoice Booking.
  has_many :invoices, -> { order(:created_at, :id) }, class_name: "ClientInvoice", dependent: :restrict_with_error, inverse_of: :booking
  # Payment follow-ups (V3 F4), oldest first; follow_up_on = the latest one's "follow up again on" date.
  has_many :follow_ups, -> { order(:created_at, :id) }, class_name: "BookingFollowUp", dependent: :delete_all, inverse_of: :booking
  # Convoy App accounts that added the booking by its Booking ID (V8-B3).
  has_many :app_links, class_name: "AppBookingLink", dependent: :delete_all, inverse_of: :booking

  enum :source, { console: "console", portal: "portal", app: "app", public: "public" }, prefix: :from, validate: true
  # client: billed to the client (invoiced after the trip); self: paid in the Convoy App when sent (Personal, Pay Myself).
  enum :payer, { client: "client", self: "self" }, prefix: :paid_by, validate: true

  normalizes :coordinator_phone, with: PhoneNormalizer::FREE
  normalizes :title, with: ->(v) { v.to_s.squish.presence }
  normalizes :receipt_uen, with: ->(v) { Uen.normalize(v) }

  # Booking ID and view-only ID (V8-B1), given on create from every source; never changed.
  before_validation :assign_codes, on: :create
  attr_readonly :code, :view_code

  validates :client, presence: { message: :required }, unless: :from_public?
  validate :client_managed, if: -> { client && will_save_change_to_client_id? }
  validates :number, presence: true
  validates :coordinator_name, presence: true
  validates :coordinator_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :title, length: { maximum: 120 }
  validates :receipt_uen, format: { with: Uen::FORMAT, message: Uen::MESSAGE }, allow_nil: true
  validates :payment_timing, inclusion: { in: BookingPayments::TIMINGS.keys }, allow_nil: true

  # When They Pay of a booking in SQL (needs bookings joined to clients): its copy, else the client's setting now.
  TIMING_SQL = "COALESCE(bookings.payment_timing, clients.payment_timing, 'month')"

  # Tab of each booking, from its trips (same rules as #tab):
  # cancelled — every trip cancelled or declined, at least one cancelled (V3 F1); pending — a trip waits (for us or the
  # client) or a cancellation request waits; rejected — no trip approved; completed — every approved trip's date has
  # passed and every run of them was completed by the driver or the office (V8-A2); approved — otherwise (dates passed
  # with a run not completed: Trip Not Completed).
  TAB_SQL = <<~SQL.squish.freeze
    CASE WHEN s.live = 0 AND s.cancelled > 0 THEN 'cancelled'
         WHEN s.waiting OR EXISTS (SELECT 1 FROM booking_cancellations c WHERE c.booking_id = bookings.id AND c.status = 'open') THEN 'pending'
         WHEN s.approved = 0 THEN 'rejected'
         WHEN s.last_approved < :today AND NOT #{RunStatus::BOOKING_RUN_OPEN_SQL} THEN 'completed' ELSE 'approved' END
  SQL
  STATS_SQL = <<~SQL.squish.freeze
    JOIN (SELECT bt.booking_id, BOOL_OR(bt.status IN ('pending', 'awaiting_ack', 'awaiting_client')) AS waiting,
                 COUNT(*) FILTER (WHERE bt.status = 'approved') AS approved,
                 COUNT(*) FILTER (WHERE bt.status = 'cancelled') AS cancelled,
                 COUNT(*) FILTER (WHERE bt.status NOT IN ('cancelled', 'rejected')) AS live,
                 MAX(bd.date) FILTER (WHERE bt.status = 'approved') AS last_approved
          FROM booking_trips bt JOIN booking_days bd ON bd.id = bt.booking_day_id GROUP BY bt.booking_id) s ON s.booking_id = bookings.id
  SQL

  scope :with_tab, ->(today = Date.current) { joins(STATS_SQL).select("bookings.*", "#{sanitize_sql_array([ TAB_SQL, { today: } ])} AS tab_value") }
  scope :in_tab, ->(tab, today = Date.current) { joins(STATS_SQL).where("#{sanitize_sql_array([ TAB_SQL, { today: } ])} = ?", tab) }
  scope :search, lambda { |q|
    next all if q.blank?

    term = q.to_s.strip
    # A number typed with spaces or "+" matches the stored E.164 by its digits.
    digits = term.match?(/\A\+?[\d\s-]+\z/) ? term.delete("^0-9") : ""
    # A Booking ID or view-only ID (or its pasted link) the caller reads out (V8-B1): exact match.
    code = BookingCodes.valid?(term) ? BookingCodes.normalize(term) : nil
    left_joins(:client).where(
      "bookings.number ILIKE :q OR bookings.coordinator_name ILIKE :q OR bookings.coordinator_email ILIKE :q " \
      "OR bookings.coordinator_phone ILIKE :q OR bookings.coordinator_org ILIKE :q OR clients.name ILIKE :q#{' OR bookings.coordinator_phone LIKE :digits' if digits.length >= 3}" \
      "#{' OR bookings.code = :code OR bookings.view_code = :code' if code}",
      q: "%#{sanitize_sql_like(term)}%", digits: "%#{digits}%", code:
    )
  }

  def self.tab_counts(scope, today = Date.current)
    counts = scope.joins(STATS_SQL).group(Arel.sql(sanitize_sql_array([ TAB_SQL, { today: } ]))).count
    TABS.index_with { |t| counts[t].to_i }.merge("all" => counts.values.sum)
  end

  # Payment filter of the Bookings list (V3 F4), in SQL: not_paid (open), overdue, follow_up_due (follow-up date has come and still
  # open), paid. See BookingPayments::Groups. Any other value: no filter.
  scope :payment_filter, lambda { |filter, today = Date.current|
    next all unless BookingPayments::Groups::FILTERS.include?(filter.to_s)

    scope = joins("JOIN #{BookingPayments::Groups.sql(today:)} ON pay.booking_id = bookings.id")
    case filter.to_s
    when "not_paid" then scope.where("pay.grp = 'open'")
    when "overdue" then scope.where("pay.od")
    when "follow_up_due" then scope.where("pay.grp = 'open' AND bookings.follow_up_on <= ?", today)
    else scope.where("pay.grp = 'paid'")
    end
  }

  # Counts of the four filters over the scope (one query). Follow-up Due is shown by the screen only when it is above 0.
  def self.payment_counts(scope, today = Date.current)
    row = scope.joins("JOIN #{BookingPayments::Groups.sql(today:)} ON pay.booking_id = bookings.id").pick(
      Arel.sql("COUNT(*) FILTER (WHERE pay.grp = 'open')"), Arel.sql("COUNT(*) FILTER (WHERE pay.od)"),
      Arel.sql(sanitize_sql_array([ "COUNT(*) FILTER (WHERE pay.grp = 'open' AND bookings.follow_up_on <= ?)", today ])),
      Arel.sql("COUNT(*) FILTER (WHERE pay.grp = 'paid')")
    )
    %i[not_paid overdue follow_up_due paid].zip(row).to_h.transform_values(&:to_i)
  end

  # A follow-up date has come (V3 F4) and the booking is not settled: the bell and the row's "Follow up today / since".
  scope :follow_up_due, ->(today = Date.current) { where("bookings.follow_up_on <= ?", today).payment_filter("follow_up_due", today) }

  def tab(today = Date.current)
    return self[:tab_value] if has_attribute?(:tab_value)

    statuses = trips.map(&:status)
    return "cancelled" if statuses.include?("cancelled") && (statuses - %w[cancelled rejected]).empty?
    return "pending" if statuses.intersect?(WAITING) || cancellation_requested?

    approved = trips.select(&:approved?)
    return "rejected" if approved.empty?

    approved.map { |t| t.day.date }.max < today && !run_not_completed? ? "completed" : "approved"
  end

  # A run of an approved trip was not completed by the driver or the office (V8-A2: not by the clock).
  def run_not_completed? = Booking.where(id:).where(RunStatus::BOOKING_RUN_OPEN_SQL).exists?

  # Every approved trip's date has passed but a run was not completed: "Trip Not Completed" (tab approved).
  def trip_not_completed?(today = Date.current)
    tab(today) == "approved" && trips.select(&:approved?).map { |t| t.day.date }.max < today
  end

  # Who the booking is for, in lists and alerts: the client, else who filled in the public form.
  def customer_name = client&.name || "#{coordinator_org.presence || coordinator_name} (public form)"

  # A customer's cancellation request waits for us (V3 F1).
  def cancellation_requested? = cancellations.any?(&:open?)

  # Status shown on the booking: Cancelled, a cancellation request waiting, a waiting trip, else Unassigned / Assigned
  # (approved trips, from Bookings::Assignment), Completed, Trip Not Completed (V8-A2) or Rejected.
  def status_label(today = Date.current)
    statuses = trips.map(&:status)
    return "Cancelled" if tab(today) == "cancelled"
    return "Cancellation Requested" if cancellation_requested?
    return "Pending Client Acknowledgement" if statuses.include?("awaiting_ack")
    return "Awaiting Client Approval" if statuses.include?("awaiting_client")
    return "Ready for Approval" if statuses.include?("pending")

    case tab(today)
    when "rejected" then "Declined"
    when "completed" then "Completed"
    else
      return "Trip Not Completed" if trip_not_completed?(today)

      trips.select(&:approved?).any?(&:unassigned) ? "Unassigned" : "Assigned"
    end
  end

  # When They Pay and the Payment Terms copied when it was made (V3 F2); older bookings use the client's setting now.
  def payment_copied? = payment_timing.present?
  # Both nil while there is no client (a public request): nothing is billed until one is picked.
  def payment_timing_now = payment_timing.presence || client&.payment_timing
  def payment_terms_now = payment_copied? ? payment_terms_days.to_i : client&.terms_days
  # Pay before the trip on an invoice (not paid in the Convoy App).
  def pay_before? = paid_by_client? && payment_timing_now == "before"

  # Estimate of the booking: its trips but the rejected and cancelled ones.
  def estimate_total = trips.reject { |t| t.rejected? || t.cancelled? }.sum(&:estimate_amount)

  # Booking ID: company code, 2-digit year, 6-digit running number for the year (SD26000141).
  def self.next_number(company, date = Date.current)
    yy = date.strftime("%y")
    "#{company.code.upcase}#{yy}#{CompanySequence.next!("booking_#{yy}").to_s.rjust(6, '0')}"
  end

  # The booking link (V8-B1): the booker's (change / cancel) and the passengers' (view only).
  def booking_url = BookingCodes.booking_url(code)
  def view_url = BookingCodes.view_url(view_code)

  private

  def assign_codes
    self.code ||= BookingCodes.generate
    self.view_code ||= BookingCodes.generate(except: code)
  end

  # V7-R2: an End Customer that is not a Managed Client can't be the booking's client.
  def client_managed
    errors.add(:client, "#{client.name} is not in Managed Clients. Add it as a client first, then pick it here") unless client.managed?
  end
end
