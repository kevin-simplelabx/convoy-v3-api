# == Schema Information
#
# Table name: companies
# Database name: primary
#
#  id                        :bigint           not null, primary key
#  accepts_personal_bookings :boolean          default(FALSE), not null
#  activated_at              :timestamptz
#  business_units_enabled    :boolean          default(FALSE), not null
#  code                      :string(6)        not null
#  corporate_shuttle_enabled :boolean          default(TRUE), not null
#  country                   :string           default("SG"), not null
#  country_set_at            :datetime
#  date_format               :string           default("dmy"), not null
#  depot_address             :text
#  depot_lat                 :decimal(10, 7)
#  depot_lng                 :decimal(10, 7)
#  external_vehicle_cap      :integer          default(10), not null
#  logo                      :string
#  name                      :string           not null
#  observed_holidays         :string           default("off"), not null
#  on_time_minutes           :integer          default(5), not null
#  operating_from            :integer          default(300), not null
#  operating_to              :integer          default(1320), not null
#  ops_email                 :string
#  ops_hours                 :string
#  ops_phone                 :string
#  ops_whatsapp              :string
#  pay_visibility            :string           default("live"), not null
#  pickup_grace_minutes      :integer          default(2), not null
#  route_list_import_enabled :boolean          default(TRUE), not null
#  school_run_enabled        :boolean          default(TRUE), not null
#  short_name                :string(12)
#  speed_limit_kmh           :integer          default(80), not null
#  started_empty             :boolean          default(FALSE), not null
#  status                    :string           default("active"), not null
#  stop_photo_auto_driver    :boolean          default(FALSE), not null
#  stop_photo_auto_parent    :boolean          default(FALSE), not null
#  theme_color               :string
#  time_format               :string           default("12"), not null
#  timezone                  :string           default("Asia/Singapore"), not null
#  tour_done_at              :datetime
#  uen                       :string(20)
#  verified_at               :datetime
#  website                   :string
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  country_set_by_id         :bigint
#
# Indexes
#
#  index_companies_on_code               (code) UNIQUE
#  index_companies_on_country_set_by_id  (country_set_by_id)
#  index_companies_on_uen                (uen) UNIQUE WHERE (uen IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (country => regions.code)
#  fk_rails_...  (country_set_by_id => users.id)
#
# A transport company: the tenant. Every company-owned record belongs to one.
class Company < ApplicationRecord
  DATE_FORMATS = %w[dmy mdy ymd dmon].freeze

  mount_uploader :logo, ImageUploader

  include SyncsOccurrences
  include MinuteTime
  # Only the Driver app pay setting is audited (HR > Audit Log).
  audited only: :pay_visibility
  include FeatureSwitches
  # V8-D1 (Q14): NRIC files of bus attendants. Off for every company; Convoy Admin turns it on (Company Settings). Off =
  # the files are hidden (no links, no uploads) and kept until the attendant is deleted.
  feature_switch :attendant_nric_files

  has_many :users, dependent: :restrict_with_error
  has_many :country_requests, class_name: "CompanyCountryRequest", dependent: :restrict_with_error
  has_one :pending_country_request, -> { pending }, class_name: "CompanyCountryRequest", inverse_of: :company
  belongs_to :country_set_by, class_name: "User", optional: true
  has_many :links, class_name: "CompanyLink", dependent: :delete_all

  # Observed Holidays Day Off / Working Day for trips without a calendar.
  after_update_commit if: :saved_change_to_observed_holidays? do
    ActsAsTenant.with_tenant(self) { resync_occurrences(Trip.kept.recurring.where(calendar_id: nil, skip_public_holidays: true)) }
  end

  enum :status, { active: "active", suspended: "suspended" }, validate: true
  enum :observed_holidays, { off: "off", work: "work" }, prefix: :observed, validate: true
  # HR > Earnings > Show Pay to Drivers in the Driver App: live = this month (in progress) and confirmed months,
  # confirmed = confirmed months only, off = My Earnings hidden.
  enum :pay_visibility, { live: "live", confirmed: "confirmed", off: "off" }, prefix: :pay, validate: true

  normalizes :code, with: ->(v) { v.to_s.strip.upcase }
  # Business registration number (Convoy Admin and Company Profile), unique when set. Singapore formats are checked; other
  # regions only for letters and digits.
  normalizes :uen, with: ->(v) { Uen.normalize(v)&.delete(" ") }

  before_validation do
    %i[ops_phone ops_whatsapp].each { self[it] = PhoneNormalizer.free(self[it], region: country) if will_save_change_to_attribute?(it) }
  end

  validates :name, presence: true
  validates :code, presence: true, uniqueness: true, format: { with: /\A[A-Z0-9]{2,6}\z/ }
  validates :short_name, length: { maximum: 12 }
  validates :uen, uniqueness: { message: "is used by another company" }, allow_nil: true
  validates :uen, format: { with: Uen::FORMAT, message: Uen::MESSAGE }, if: -> { uen && country == "SG" }
  validates :uen, format: { with: /\A[A-Z0-9-]{4,20}\z/, message: "can have letters, digits and - only" }, if: -> { uen && country != "SG" }
  validates :country, inclusion: { in: ->(_) { Country.codes } }
  validates :country, inclusion: { in: ->(_) { Country.live_codes }, message: "is not open yet" }, if: :will_save_change_to_country?
  validates :date_format, inclusion: { in: DATE_FORMATS }
  validates :time_format, inclusion: { in: TimeText::FORMATS }
  # Scheduler window: 30-minute steps, To earlier than From runs past midnight, From = To is refused.
  minute_time :operating_from, :operating_to
  validates :operating_from, :operating_to, inclusion: { in: ->(_) { (0..1410).step(30).to_a }, message: "must be on the hour or half hour" }
  validate :operating_hours_differ
  validates :pickup_grace_minutes, numericality: { only_integer: true, in: 0..30 }
  validates :timezone, inclusion: { in: ActiveSupport::TimeZone::MAPPING.values.uniq | TZInfo::Timezone.all_identifiers }
  validates :theme_color, format: { with: /\A#\h{6}\z/ }, allow_blank: true
  validates :external_vehicle_cap, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :website, format: { with: %r{\Ahttps?://\S+\z}i, message: "must start with http:// or https://" }, allow_blank: true
  validates :ops_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :ops_phone, :ops_whatsapp, phone: { possible: true, allow_blank: true }

  # Company depot (Plan, V4-F1): `depot_address` is also shown to drivers; its map pin is depot_lat / depot_lng. A new or cleared address
  # without a new pin drops the old pin (it would point to the wrong place).
  before_validation :reset_depot_pin
  validates :depot_lat, numericality: { greater_than_or_equal_to: -90, less_than_or_equal_to: 90 }, allow_nil: true
  validates :depot_lng, numericality: { greater_than_or_equal_to: -180, less_than_or_equal_to: 180 }, allow_nil: true
  validate { errors.add(:depot_lat, "needs a longitude too") if depot_lat.nil? != depot_lng.nil? }

  # Convoy has checked the company's business registration (set by Convoy Admin; the Driver app shows Verified).
  def verified? = verified_at.present?

  def verified=(value)
    self.verified_at = ActiveModel::Type::Boolean.new.cast(value) ? (verified_at || Time.current) : nil
  end

  # Convoy Admin > Sign-ups: suspended, using (its first run has ended: activated_at) or new.
  def usage
    if suspended? then "suspended"
    elsif activated_at then "using"
    else "new"
    end
  end

  # Convoy Admin search: name, code, UEN, ops email, or the name / email of the company's owner (the contact).
  def self.search(text)
    q = text.to_s.strip
    return all if q.blank?

    like = "%#{sanitize_sql_like(q)}%"
    where("companies.name ILIKE :like OR companies.code ILIKE :like OR companies.uen ILIKE :like OR companies.ops_email ILIKE :like " \
          "OR EXISTS (SELECT 1 FROM users u WHERE u.company_id = companies.id AND u.owner AND u.discarded_at IS NULL " \
          "AND (u.name ILIKE :like OR u.email ILIKE :like))", like:)
  end

  # Country: picked once, then locked (a change is a CompanyCountryRequest Convoy approves).
  def country_locked? = country_set_at.present?

  def self.ransackable_attributes(_auth = nil) = %w[name code country status uen]

  DATE_PATTERNS = { "dmy" => "%d/%m/%Y", "mdy" => "%m/%d/%Y", "ymd" => "%Y-%m-%d", "dmon" => "%-d %b %Y" }.freeze

  # A date in the company's Date Format (messages written by the server; the front end formats its own).
  def format_date(date) = date&.strftime(DATE_PATTERNS.fetch(date_format))

  # The same for code with no company record at hand: the current tenant's format (dmy without one).
  def self.date_text(date, company = ActsAsTenant.current_tenant)
    company ? company.format_date(date) : date&.strftime(DATE_PATTERNS["dmy"])
  end

  # A time of day (minutes), a moment and a from-to in the company's Time Format (TimeText).
  def format_time(minutes) = TimeText.hm(minutes, time_format)
  def format_time_at(time) = TimeText.at(time, time_format)
  def format_time_range(from, to) = TimeText.range(from, to, time_format)

  # As date_text, for texts that are saved: always the company's format, never the reader's own.
  def self.time_text(minutes, company = ActsAsTenant.current_tenant) = TimeText.hm(minutes, text_format(company))
  def self.time_text_at(time, company = ActsAsTenant.current_tenant) = TimeText.at(time, text_format(company))
  def self.text_format(company) = company&.time_format || TimeText::DEFAULT

  private

  def reset_depot_pin
    return unless depot_address_changed? && !depot_lat_changed? && !depot_lng_changed?

    self.depot_lat = self.depot_lng = nil
  end

  def operating_hours_differ
    errors.add(:operating_to, "must differ from From") if operating_from.present? && operating_from == operating_to
  end
end
