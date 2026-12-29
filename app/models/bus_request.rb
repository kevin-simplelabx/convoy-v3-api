# A Bus Service Request (Convoy OS requests.js): a new service or renewal for an academic year, a change of address,
# a change of service or a stop, sent by a parent in the Convoy App (source app) or added in Convoy OS on their behalf
# (console). Statuses use the app's words; Lapsed and Stopped are read from the dates, not stored. Mid-year requests
# (sent after the year's service started) are acknowledged with an answer date, which can move with a reason.
# == Schema Information
#
# Table name: bus_requests
# Database name: primary
#
#  id                   :bigint           not null, primary key
#  ack_note             :text
#  ack_plan_weeks       :integer
#  acked_at             :timestamptz
#  address              :string
#  adds                 :boolean          default(FALSE), not null
#  am                   :boolean          default(TRUE), not null
#  answer_by            :date
#  birth_date           :date
#  cca                  :boolean          default(FALSE), not null
#  cca_days             :integer          default([]), not null, is an Array
#  cca_from             :date
#  child_name           :string           not null
#  class_name           :string
#  code                 :string           not null
#  confirm_note         :text
#  confirmed_at         :timestamptz
#  current_fare         :decimal(12, 2)
#  dropoff_address      :string
#  dropoff_lat          :decimal(10, 7)
#  dropoff_lng          :decimal(10, 7)
#  dropoff_postal       :string
#  earliest_on          :date
#  early                :boolean          default(FALSE), not null
#  effective_on         :date
#  ended_at             :timestamptz
#  ended_on             :date
#  estimate             :decimal(12, 2)
#  fee_paid             :boolean          default(TRUE), not null
#  fix_note             :string
#  fix_why              :string
#  kind                 :string           default("new"), not null
#  km                   :decimal(6, 2)
#  last_on              :date
#  lat                  :decimal(10, 7)
#  level                :string
#  level_moved_on       :date
#  lng                  :decimal(10, 7)
#  medical              :text
#  mid                  :boolean          default(FALSE), not null
#  new_home             :jsonb
#  new_stop             :string
#  notice_n             :integer
#  notice_unit          :string
#  old_address          :string
#  old_am               :boolean
#  old_cca              :boolean
#  old_pm               :boolean
#  old_postal           :string
#  parent_email         :string
#  parent_name          :string
#  parent_phone         :string
#  pay_to               :date
#  plan_lines           :string           default([]), not null, is an Array
#  planned_at           :timestamptz
#  planned_ok           :boolean
#  pm                   :boolean          default(TRUE), not null
#  policy_version       :integer
#  postal               :string
#  reason               :string
#  renew                :boolean          default(FALSE), not null
#  rider_patched_on     :date
#  same                 :boolean          default(FALSE), not null
#  source               :string           default("app"), not null
#  start_on             :date
#  start_when           :string
#  status               :string           default("Requested"), not null
#  stay_address         :string
#  stay_lat             :decimal(10, 7)
#  stay_lng             :decimal(10, 7)
#  stay_postal          :string
#  stop_why             :string
#  stop_why_note        :string
#  student_no           :string
#  submitted_at         :timestamptz      not null
#  tags                 :string           default([]), not null, is an Array
#  tell_driver_at       :datetime
#  tell_driver_mode     :string
#  tell_others_at       :datetime
#  tell_others_mode     :string
#  terms_agreed_at      :timestamptz
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  academic_year_id     :bigint
#  acked_by_id          :bigint
#  app_account_id       :bigint
#  company_id           :bigint           not null
#  confirmed_by_id      :bigint
#  dependant_id         :bigint
#  ended_by_id          :bigint
#  family_id            :bigint
#  household_id         :bigint
#  registration_bill_id :bigint
#  school_id            :bigint           not null
#  school_rider_id      :bigint
#
# Indexes
#
#  index_bus_requests_on_academic_year_id               (academic_year_id)
#  index_bus_requests_on_app_account_id                 (app_account_id)
#  index_bus_requests_on_company_id_and_code            (company_id,code) UNIQUE
#  index_bus_requests_on_dependant_id                   (dependant_id)
#  index_bus_requests_on_family_id                      (family_id)
#  index_bus_requests_on_household_id                   (household_id)
#  index_bus_requests_on_registration_bill_id           (registration_bill_id)
#  index_bus_requests_on_school_id                      (school_id)
#  index_bus_requests_on_school_id_and_kind_and_status  (school_id,kind,status)
#  index_bus_requests_on_school_rider_id                (school_rider_id)
#
# Foreign Keys
#
#  fk_rails_...  (academic_year_id => academic_years.id)
#  fk_rails_...  (acked_by_id => users.id)
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (confirmed_by_id => users.id)
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => nullify
#  fk_rails_...  (ended_by_id => users.id)
#  fk_rails_...  (family_id => families.id) ON DELETE => nullify
#  fk_rails_...  (household_id => households.id) ON DELETE => nullify
#  fk_rails_...  (registration_bill_id => school_bills.id) ON DELETE => nullify
#  fk_rails_...  (school_id => schools.id)
#  fk_rails_...  (school_rider_id => school_riders.id) ON DELETE => nullify
#
class BusRequest < ApplicationRecord
  include TenantScoped
  audited associated_with: :school

  KINDS = %w[new adr svc stop].freeze
  SOURCES = %w[app console sample].freeze
  STATUSES = [ "Requested", "Under Review", "Accepted", "Active", "Waitlisted", "Declined", "Withdrawn", "Not Agreed", "Stopping", "Stopped" ].freeze
  STOP_WHY = { "leave" => "Leaving the school", "move" => "Moving house", "noneed" => "No longer needed" }.freeze
  TONES = { "Requested" => "info", "Under Review" => "info", "Accepted" => "success", "Active" => "success", "Waitlisted" => "warning",
            "Declined" => "danger", "Lapsed" => "neutral", "Withdrawn" => "neutral", "Not Agreed" => "warning", "Stopping" => "warning",
            "Stopped" => "neutral" }.freeze
  STARTS = %w[asap first pref fixed].freeze
  FIX_WHY = { "move" => "moving house", "ready" => "not ready to start before then" }.freeze

  belongs_to :school
  belongs_to :academic_year, optional: true
  belongs_to :family, optional: true
  belongs_to :school_rider, optional: true
  # Sent from the Convoy App: the Family, the child and the adult who sent it (platform ids; nil for console requests).
  belongs_to :household, optional: true
  belongs_to :dependant, optional: true
  belongs_to :app_account, optional: true
  belongs_to :registration_bill, class_name: "SchoolBill", optional: true
  belongs_to :acked_by, class_name: "User", optional: true
  belongs_to :confirmed_by, class_name: "User", optional: true
  belongs_to :ended_by, class_name: "User", optional: true
  has_many :plan_changes, class_name: "SchoolPlanChange", dependent: :nullify
  has_one :first_bill, -> { where(kind: "first") }, class_name: "SchoolBill", dependent: :nullify, inverse_of: :bus_request
  has_many :sessions, class_name: "BusRequestSession", dependent: :delete_all, inverse_of: :bus_request
  # What it changed on the routes and who was told (a route change can hold several requests from the same date).
  has_and_belongs_to_many :route_changes, join_table: :bus_request_route_changes
  has_many :events, -> { order(:at, :id) }, class_name: "BusRequestEvent", dependent: :delete_all, inverse_of: :bus_request
  # The fares offered, oldest first; the company's latest one is the request's offer.
  has_many :fare_offers, -> { order(:id) }, class_name: "BusRequestFareOffer", dependent: :delete_all, inverse_of: :bus_request
  has_one :offer, -> { where(source: "office").order(id: :desc) }, class_name: "BusRequestFareOffer", inverse_of: :bus_request
  has_many :answer_moves, -> { order(:moved_at, :id) }, class_name: "BusRequestAnswerMove", dependent: :delete_all, inverse_of: :bus_request

  normalizes :parent_phone, with: PhoneNormalizer::FREE

  validates :code, presence: true, uniqueness: { scope: :company_id }
  validates :kind, inclusion: { in: KINDS }
  validates :source, inclusion: { in: SOURCES }
  validates :status, inclusion: { in: STATUSES }
  validates :start_when, inclusion: { in: STARTS }, allow_nil: true
  validates :child_name, presence: true

  before_validation { self.code ||= format("REQ-%04d", CompanySequence.next!(:bus_request)) }
  # The Family of an app request hears about every status change (ConvoyApp::Alerts::Requests), once the change is committed;
  # remembered on save because a later save in the same transaction would hide it from saved_changes.
  after_update { @status_moved = true if saved_change_to_status? }
  after_commit(on: :update) do
    next unless @status_moved

    @status_moved = false
    ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Requests.call(self) } if household_id
  end

  # The bus answers of the school's open requests: this one asks for something else, or its seat was taken or given back.
  ANSWER_COLUMNS = %w[status am pm start_on effective_on last_on lat lng postal dropoff_postal dropoff_lat dropoff_lng new_stop school_rider_id].freeze
  after_save { @answers_moved = true if saved_changes.keys.intersect?(ANSWER_COLUMNS) }
  after_commit(on: %i[create update]) do
    next unless @answers_moved

    @answers_moved = false
    BusRequestAnswersJob.later(school_id)
  end

  scope :of_kind, ->(kind) { where(kind:) }
  scope :not_withdrawn, -> { where.not(status: "Withdrawn") }
  scope :from_household, ->(household) { where(household_id: household.id) }

  # The status as people read it: an accepted new request whose first invoice is not paid by the end of the offer (the
  # invoice's due_at) has Lapsed; a stop past its last day has Stopped.
  def live_status(now = Time.current)
    return "Lapsed" if status == "Accepted" && kind == "new" && first_bill&.due_at && first_bill.due_at < now && !first_bill.paid?
    return "Stopped" if status == "Stopping" && last_on && last_on < now.to_date

    status
  end

  def renewing? = tags.include?("Renewing")
  # A change the company confirmed at a fare or a date the parent has to agree to.
  def waiting_for_parent? = status == "Accepted" && kind != "new"
  # A change of address of a 2-way rider that moves one session only: stay_* = the place of the other session.
  def stays? = kind == "adr" && stay_postal.present?

  # The parent's answer to a change: wait | yes | no; nil when they were not asked.
  def agree
    return if kind == "new"
    return "wait" if waiting_for_parent?

    offer&.accepted_at ? "yes" : offer&.declined_at ? "no" : nil
  end

  # A new offer of the company, from now on the request's offer.
  def offer!(**attrs)
    row = fare_offers.create!(company:, source: "office", **attrs)
    association(:offer).reset
    row
  end

  # The last fare the parent accepted (with the request, or an offer), or nil.
  def accepted_offer = fare_offers.select(&:accepted_at).max_by(&:id)
  def stop_reason = stop_why == "other" ? stop_why_note.presence || "Other reason" : STOP_WHY.fetch(stop_why.to_s, "Not given")

  # Two ways, Morning only or Afternoon only, plus the CCA bus.
  def self.service_text(am, pm, cca)
    base = am && pm ? "Two ways" : am ? "Morning only" : pm ? "Afternoon only" : "Not given"
    cca ? "#{base} + CCA bus" : base
  end
  def fixed_why = fix_why == "other" ? fix_note.to_s.strip : FIX_WHY[fix_why].to_s

  def log!(text, by:, at: Time.current)
    user = by.is_a?(User) ? by : nil
    events.create!(at:, by_name: user&.name || by.to_s, user:, text:)
  end
end
