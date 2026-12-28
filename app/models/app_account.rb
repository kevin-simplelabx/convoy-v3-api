# One person in the Convoy App, platform-wide (not per company): their name as everyone sees it (Show My Name As), photo,
# notification switches and every mobile and email they verified (identities). Log In: the mobile by code, the personal
# email by password (set only once the account has a personal email), a work email by code (Work tab), or Face ID on a
# phone that turned it on (phones). Companies keep their own records of the person (riders' guardians, client users,
# bookings) and link to this account.
# delete_requested_at = Delete Account asked: removed 30 days later unless they sign in again.
# == Schema Information
#
# Table name: app_accounts
# Database name: primary
#
#  id                          :bigint           not null, primary key
#  delete_requested_at         :datetime
#  encrypted_password          :string           default(""), not null
#  first_name                  :string
#  joined_via                  :string
#  last_name                   :string
#  last_sign_in_at             :datetime
#  name_order                  :string           default("first"), not null
#  notify_email                :boolean          default(TRUE), not null
#  notify_push                 :boolean          default(TRUE), not null
#  notify_sms                  :boolean          default(FALSE), not null
#  password_set_at             :timestamptz
#  photo                       :string
#  shuttle_alerts_paused_until :date
#  terms_accepted_at           :datetime
#  time_format                 :string           default("12"), not null
#  created_at                  :datetime         not null
#  updated_at                  :datetime         not null
#
# Indexes
#
#  index_app_accounts_on_delete_requested_at  (delete_requested_at) WHERE (delete_requested_at IS NOT NULL)
#
class AppAccount < ApplicationRecord
  DELETE_AFTER = 30.days
  # Password rules of the Convoy App (V2): 8+ characters with a letter and a number.
  PASSWORD_RULES = { /[A-Za-z]/ => "a letter", /\d/ => "a number" }.freeze

  devise :database_authenticatable, :jwt_authenticatable, jwt_revocation_strategy: Devise::JWT::RevocationStrategies::Null

  audited only: %i[first_name last_name name_order photo notify_push notify_sms notify_email time_format terms_accepted_at
                   delete_requested_at password_set_at]

  mount_uploader :photo, ImageUploader

  has_many :identities, -> { order(:kind, :tag, :id) }, class_name: "AppIdentity", dependent: :delete_all, inverse_of: :app_account
  has_many :jwts, class_name: "AppJwt", dependent: :delete_all
  has_many :phones, class_name: "AppPhone", dependent: :delete_all
  has_many :devices, class_name: "AppDevice", dependent: :delete_all
  has_many :household_members, dependent: :delete_all
  has_many :client_riders, dependent: nil # the database cascades; company data is read per company
  has_many :booking_links, class_name: "AppBookingLink", dependent: nil # V8-B3; the database cascades
  has_many :notifications, class_name: "AppNotification", dependent: :delete_all
  has_many :saved_points, -> { order(:name) }, class_name: "AppSavedPoint", dependent: :delete_all

  normalizes :first_name, :last_name, with: ->(v) { v.to_s.squish.presence }

  validates :name_order, inclusion: { in: %w[first last] }
  validates :time_format, inclusion: { in: TimeText::FORMATS }
  validates :first_name, :last_name, length: { maximum: 60 }
  validates :password, length: { within: Devise.password_length, message: "needs at least 8 characters" }, confirmation: true, allow_nil: true
  validate :password_rules

  scope :due_for_deletion, -> { where(delete_requested_at: ...DELETE_AFTER.ago) }
  # Nobody can come back to it: no phone signed in, and either no mobile / email left (its last one moved to another
  # account) or Create Your Account never finished; older than 30 days.
  scope :abandoned, lambda {
    where(created_at: ...DELETE_AFTER.ago)
      .where.not(id: AppJwt.where(exp: Time.current..).select(:app_account_id))
      .merge(where(terms_accepted_at: nil).or(where.not(id: AppIdentity.select(:app_account_id))))
  }

  # Create Your Account done (name and terms).
  def profile_complete? = first_name.present? && last_name.present? && terms_accepted_at.present?

  # "Rachel Tan" or "Tan Mei Ling" as the person chose.
  def display_name
    parts = name_order == "last" ? [ last_name, first_name ] : [ first_name, last_name ]
    parts.compact_blank.join(" ").presence
  end

  # No mobile or email left (moved to another account): the app asks to add one, else the account is lost on sign-out.
  def needs_identity? = identities.empty?

  # Their Family membership (the one they are active in), and the Family.
  def household_member = household_members.active.includes(:household).find { it.household.kept? }

  def household = household_member&.household

  def mobile = identities.find { it.kind == "mobile" }

  def personal_email = identities.find { it.kind == "email" && it.tag == "personal" }

  def work_emails = identities.select(&:work?)

  def password_set? = password_set_at.present?

  # Only work emails (signed up on the Work tab): logs in by code to a work email, no password.
  def work_only? = identities.any? && identities.none?(&:personal?)

  # What the Log-in card and the Secure-your-account card on Home need.
  def login_info = { password_set: password_set?, personal_mobile: mobile.present?, personal_email: personal_email.present?, work_only: work_only? }

  private

  def password_rules
    missing = PASSWORD_RULES.reject { |rule, _| password.to_s.match?(rule) }.values
    errors.add(:password, "needs #{missing.to_sentence}") if password && missing.any?
  end
end
