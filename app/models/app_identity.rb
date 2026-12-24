# A verified mobile number or email of a Convoy App account. Mobiles are always personal; one mobile and one personal
# email per account, and a work email per employer domain (never a personal mail provider). A value belongs to one account:
# a reissued mobile moves to whoever verifies it (AppIdentityMove). Work emails are checked again every 12 months; past
# that date the employer and school links they found are paused until verified again.
# == Schema Information
#
# Table name: app_identities
# Database name: primary
#
#  id             :bigint           not null, primary key
#  domain         :string
#  kind           :string           not null
#  tag            :string           not null
#  value          :string           not null
#  verified_at    :datetime         not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  app_account_id :bigint           not null
#
# Indexes
#
#  index_app_identities_on_app_account_id    (app_account_id)
#  index_app_identities_on_domain            (domain) WHERE ((tag)::text = 'work'::text)
#  index_app_identities_on_kind_and_value    (kind,value) UNIQUE
#  index_app_identities_one_personal         (app_account_id,kind) UNIQUE WHERE ((tag)::text = 'personal'::text)
#  index_app_identities_one_work_per_domain  (app_account_id,domain) UNIQUE WHERE ((tag)::text = 'work'::text)
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => cascade
#
class AppIdentity < ApplicationRecord
  REVERIFY_EVERY = 12.months
  REVERIFY_WARN = 30.days

  audited associated_with: :app_account

  belongs_to :app_account, inverse_of: :identities

  enum :kind, { mobile: "mobile", email: "email" }, validate: true
  enum :tag, { personal: "personal", work: "work" }, validate: true

  normalizes :value, with: ->(v) { v.to_s.strip }

  validates :value, presence: true, uniqueness: { scope: :kind }
  validates :verified_at, presence: true
  validate :value_format

  # Stored as the services look it up ("+6591882045", lower-case email), whoever writes it (seed, console).
  before_validation do
    self.value = ConvoyApp.normalize(kind, value) if kind.present? && value.present?
    self.domain = email? ? value.to_s.split("@").last : nil
  end

  SG_MOBILE = /\A\+65[89]\d{7}\z/

  # E.164 of a mobile of any country. The app is not tied to a company, so a number typed without a country code is a
  # Singapore one ("9188 2045" -> "+6591882045"); what can't be read stays as digits.
  def self.normalize_mobile(value)
    digits = value.to_s.gsub(/[^\d+]/, "")
    return "+65#{digits}" if digits.match?(/\A[89]\d{7}\z/)
    return digits if digits.start_with?("+65")

    PhoneNormalizer.call(value, region: PhoneNormalizer::DEFAULT_REGION)
  end

  # Singapore: 8 digits starting with 8 or 9. Other countries: a full, valid number.
  def self.valid_mobile?(value)
    value = value.to_s
    return value.match?(SG_MOBILE) if value.start_with?("+65")

    value.start_with?("+") && Phonelib.valid?(value)
  end

  def self.mobile_error(value)
    digits = value.to_s.gsub(/[^\d+]/, "")
    return "Enter an 8-digit Singapore mobile number" unless digits.start_with?("+") && !digits.start_with?("+65")

    "Enter the full mobile number with its country code"
  end

  def self.valid_email?(value) = value.to_s.match?(/\A[^@\s]+@[^@\s]+\.[a-z]{2,}\z/i)

  # A sign-in contact can't be removed, only changed (R8): the personal mobile and email, the work email a Work-tab account
  # was made with (its first work email, as the HTML), and the last identity left.
  def self.sign_in?(identity, all)
    return true if identity.personal? || all.size <= 1

    identity.email? && identity.app_account.joined_via == "work" && identity == all.select { it.email? && it.work? }.min_by(&:id)
  end

  # "+65 9188 2045" / the email.
  def display
    return value unless mobile?

    value.match?(SG_MOBILE) ? value.sub(/\A\+65(\d{4})(\d{4})\z/, '+65 \1 \2') : PhoneNormalizer.display(value)
  end

  # Work email: next check date, and whether its links are paused (past it) or the warning shows (30 days before).
  def reverify_due_on = work? ? (verified_at + REVERIFY_EVERY).to_date : nil

  def reverify_state(today = Date.current)
    return unless work?
    return "paused" if today >= reverify_due_on
    return "due_soon" if today >= reverify_due_on - REVERIFY_WARN

    "ok"
  end

  def links_paused?(today = Date.current) = reverify_state(today) == "paused"

  private

  def value_format
    if mobile?
      errors.add(:value, "Enter a valid mobile number") unless self.class.valid_mobile?(value)
      errors.add(:tag, "A mobile number is always personal") if work?
    elsif !self.class.valid_email?(value)
      errors.add(:value, "Enter a valid email address")
    elsif work? && ConvoyApp.free_mail?(domain)
      errors.add(:value, "A personal email provider can't be used as a work email. Add it as your personal email instead")
    end
  end
end
