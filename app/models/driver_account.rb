# One person who signs in to the Convoy Driver app, by mobile number (one-time code). Platform-wide: the profile belongs
# to the person and travels with them; each transport company keeps its own record of them (an own driver or an operator
# driver), linked here by mobile number. Those records are the memberships: pending = an invitation, active = working
# for that company, past = left (Employment History).
# == Schema Information
#
# Table name: driver_accounts
# Database name: primary
#
#  id                    :bigint           not null, primary key
#  address               :text
#  country               :string
#  date_of_birth         :date
#  deletion_requested_at :timestamptz
#  email                 :string
#  email_verified_at     :timestamptz
#  encrypted_password    :string           default(""), not null
#  id_number             :text
#  id_number_masked      :string
#  last_sign_in_at       :datetime
#  name                  :string
#  nationality           :string
#  password_set_at       :datetime
#  phone                 :string           not null
#  phone_verified_at     :datetime
#  photo                 :string
#  postal_code           :string
#  preferred_name        :string
#  residential_status    :string
#  singpass_fields       :string           default([]), not null, is an Array
#  singpass_verified_at  :datetime
#  suspended_at          :timestamptz
#  suspended_reason      :string(300)
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  suspended_by_id       :bigint
#
# Indexes
#
#  index_driver_accounts_on_created_at_and_id   (created_at,id)
#  index_driver_accounts_on_deletion_requested  (deletion_requested_at) WHERE (deletion_requested_at IS NOT NULL)
#  index_driver_accounts_on_email               (email) UNIQUE WHERE (email IS NOT NULL)
#  index_driver_accounts_on_phone               (phone) UNIQUE
#  index_driver_accounts_on_suspended_by_id     (suspended_by_id) WHERE (suspended_by_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (country => regions.code)
#  fk_rails_...  (suspended_by_id => users.id) ON DELETE => nullify
#
class DriverAccount < ApplicationRecord
  # Residential status options of the app (the first is its default).
  RESIDENTIAL_STATUSES = [ "Citizen", "Permanent Resident", "Work Pass", "Other" ].freeze
  # Delete Account: the profile, licences and photos are removed this long after the request unless the driver signs in.
  DELETION_GRACE = 30.days
  # Personal Details the driver can fill in; the ones Singpass verified (singpass_fields) are locked.
  # Longest Preferred Name (what the driver goes by; the app greets them with it).
  PREFERRED_NAME_MAX = 20
  PROFILE_FIELDS = %w[name preferred_name date_of_birth nationality residential_status id_number address postal_code].freeze
  # Regions the app offers before log-in (sent with every sign-in, kept as the account's market).
  # Password rules of the Driver app (V2): 8+ characters with a lower case, an upper case, a number and a special character.
  PASSWORD_RULES = { /[a-z]/ => "a lower case letter", /[A-Z]/ => "an upper case letter", /\d/ => "a number",
                     /[^A-Za-z0-9]/ => "a special character" }.freeze

  devise :database_authenticatable, :jwt_authenticatable, jwt_revocation_strategy: Devise::JWT::RevocationStrategies::Null

  audited except: %i[encrypted_password id_number last_sign_in_at]

  mount_uploader :photo, ImageUploader
  encrypts :id_number

  scope :due_for_deletion, -> { where(deletion_requested_at: ..DELETION_GRACE.ago) }

  # Convoy Admin > Sign-ups: Convoy suspended the account (reason required): no sign-in, no new trips (V5-A4).
  belongs_to :suspended_by, class_name: "User", optional: true
  has_many :drivers, dependent: :nullify
  has_many :operator_drivers, dependent: :nullify
  has_many :jwts, class_name: "DriverJwt", dependent: :delete_all
  has_many :phones, class_name: "DriverPhone", dependent: :delete_all
  has_many :devices, class_name: "DriverDevice", dependent: :delete_all
  has_many :shifts, class_name: "DriverShift", dependent: :delete_all
  has_one :location, class_name: "DriverLocation", dependent: :delete
  has_one :app_status, class_name: "DriverAppStatus", dependent: :delete
  has_many :licences, -> { order(:created_at, :id) }, class_name: "DriverLicence", dependent: :destroy, inverse_of: :driver_account

  normalizes :phone, with: PhoneNormalizer
  normalizes :email, with: ->(v) { v.to_s.strip.downcase.presence }
  normalizes :name, :preferred_name, with: ->(v) { v.to_s.squish.presence }

  validates :phone, presence: true, uniqueness: true, phone: { possible: true, allow_blank: true }
  validates :preferred_name, length: { maximum: PREFERRED_NAME_MAX }
  validates :email, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_nil: true
  validates :password, length: { within: Devise.password_length, message: "Make the password at least 8 characters long" }, confirmation: true, allow_nil: true
  validate :password_rules
  validates :country, inclusion: { in: ->(_) { Country.codes } }, allow_nil: true
  validates :suspended_reason, length: { maximum: 300 }
  validates :residential_status, inclusion: { in: RESIDENTIAL_STATUSES }, allow_nil: true
  validates :postal_code, format: { with: /\A\d{6}\z/, message: "Enter the postal code as 6 digits, like 238801" }, allow_blank: true
  validate :date_of_birth_in_past

  normalizes :id_number, with: ->(v) { v.to_s.gsub(/\s+/, "").upcase.presence }
  after_create :add_welcome

  before_save { self.id_number_masked = DriverKycProfile.mask(id_number) if id_number_changed? }

  # The Welcome line at the top of a new account's bell.
  def add_welcome
    ActsAsTenant.without_tenant do
      DriverNotification.create!(driver_account: self, kind: "welcome", title: "Welcome to Convoy",
                                 body: "You are all set. Transport companies connect with you using your mobile number, and their requests show here.")
    end
  end

  def password_set? = password_set_at.present?

  def email_verified? = email.present? && email_verified_at.present?

  # "b***o@gmail.com": where an email code went.
  def email_masked = email && self.class.mask_email(email)

  def self.mask_email(email)
    name, domain = email.to_s.split("@", 2)
    "#{name[0]}***#{name[-1] if name.size > 1}@#{domain}"
  end

  def singpass_verified? = singpass_verified_at.present?

  def locked_fields = singpass_verified? ? singpass_fields : []

  # FIN for pass holders, else NRIC.
  def id_label = residential_status.to_s.match?(/work pass/i) ? "FIN" : "NRIC"

  # Address as one line, with the postal code: "Blk 310 Tampines St 33 #07-114, Singapore 520310".
  def full_address = [ address, postal_code && "Singapore #{postal_code}" ].compact_blank.join(", ").presence

  # Complete My Profile (the "You are in!" checklist, in this order): what companies check before they send trips. Only
  # Personal Details is required; the rest is recommended. A licence counts when it was captured (no classes needed).
  def completeness
    licence = ->(kind) { licences.any? { it.kind == kind && (it.captured? || it.classes.present?) } }
    items = [
      [ :phone, phone_verified_at.present?, false ],
      [ :personal_details, name.present? && date_of_birth.present?, true ],
      [ :email_password, email.present? && password_set?, false ],
      [ :driving_licence, licence.("dl"), false ],
      [ :vocational_licence, licence.("vl"), false ],
      [ :photo, photo.present?, false ],
      [ :address, address.present?, false ]
    ].map { |key, done, required| { key:, done:, required: } }
    { done: items.count { it[:done] }, total: items.size, required_done: items.select { it[:required] }.all? { it[:done] }, items: }
  end

  def deletion_scheduled? = deletion_requested_at.present?

  def suspended? = suspended_at.present?

  # The day the profile is removed unless the driver signs in before.
  def deletion_on = deletion_requested_at && (deletion_requested_at + DELETION_GRACE).to_date

  def phone_display = Phonelib.parse(phone).then { |p| p.valid? ? p.international : phone }

  # Every company record of this person that the app shows: invitations, current and past companies (not declined
  # or deleted), in any company. with: more associations to preload.
  def memberships(with: [])
    ActsAsTenant.without_tenant do
      [ drivers, operator_drivers ].flat_map do |scope|
        scope.kept.where(status: %w[pending active past]).includes(:company, *with, *(scope.klass == OperatorDriver ? [ :operator ] : [])).to_a
      end.sort_by { |m| [ DriverMembership::ORDER.index(m.status), m.company.name ] }
    end
  end

  # The membership with this key ("driver-4", "operator_driver-2"), or nil.
  def membership(key) = memberships.find { |m| DriverMembership.key(m) == key.to_s }

  # Pending and active company records with this mobile number not yet linked to anyone: they become this person's. Past
  # ones stay unlinked (a recycled number must not show someone else's history).
  def link_memberships!
    ActsAsTenant.without_tenant do
      [ Driver, OperatorDriver ].each { |klass| klass.live.where(phone:, driver_account_id: nil).update_all(driver_account_id: id) } # rubocop:disable Rails/SkipsModelValidations
    end
  end

  # Active company records: the companies that see this profile (their copy is kept after the driver leaves).
  def active_memberships(with: []) = memberships(with:).select(&:active?)

  # Convoy Admin search: name, mobile (digits, spaces ignored), email or the name of a connected company (any record not
  # declined or deleted).
  def self.search(text)
    q = text.to_s.strip
    return all if q.blank?

    like = "%#{sanitize_sql_like(q)}%"
    digits = q.delete("^0-9")
    company = ->(table) { "EXISTS (SELECT 1 FROM #{table} m JOIN companies c ON c.id = m.company_id WHERE m.driver_account_id = driver_accounts.id " \
                          "AND m.discarded_at IS NULL AND m.status IN ('pending', 'active', 'past') AND c.name ILIKE :like)" }
    where([ "driver_accounts.name ILIKE :like OR driver_accounts.email ILIKE :like",
            ("driver_accounts.phone LIKE :digits" if digits.size >= 3), company.("drivers"), company.("operator_drivers") ].compact.join(" OR "),
          like:, digits: "%#{digits}%")
  end

  # The account for a mobile number, created on first sign-in.
  def self.for_phone!(phone)
    find_or_create_by!(phone: normalize_value_for(:phone, phone))
  rescue ActiveRecord::RecordNotUnique
    retry
  end

  private

  def password_rules
    missing = PASSWORD_RULES.reject { |rule, _| password.to_s.match?(rule) }.values
    errors.add(:password, "Make the password stronger: it needs #{missing.to_sentence}") if password && missing.any?
  end

  def date_of_birth_in_past
    errors.add(:date_of_birth, "Enter a date of birth in the past. #{date_of_birth} has not happened yet") if date_of_birth && date_of_birth >= Date.current
  end
end
