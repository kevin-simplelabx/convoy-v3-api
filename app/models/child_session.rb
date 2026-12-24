# A child signed in on their own phone with Child Login (ConvoyApp::ChildLogin): token scope "child", only /app/child/*.
# No expiry and the child cannot sign out; an adult with rights on the child signs them out (the row is deleted: the next
# call is 401, the WebSocket closes). One phone per child (a new sign-in ends the old phone) and one child per phone.
# Only SHA-256 digests of the token and of the app's device id are stored.
# pass_id + pass_secret: the key of the rotating boarding pass (ConvoyApp::ChildLogin::Pass), made per session, so signing
# out also kills the passes of that phone.
# == Schema Information
#
# Table name: child_sessions
# Database name: primary
#
#  id                :bigint           not null, primary key
#  device_digest     :string           not null
#  device_name       :string
#  last_used_at      :datetime
#  notify_changes    :boolean          default(TRUE), not null
#  notify_near       :boolean          default(TRUE), not null
#  pass_secret       :text             not null
#  platform          :string
#  push_token        :string
#  signed_in_by_name :string           not null
#  token_digest      :string           not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  dependant_id      :bigint           not null
#  pass_id           :string           not null
#  signed_in_by_id   :bigint
#
# Indexes
#
#  index_child_sessions_on_dependant_id     (dependant_id) UNIQUE
#  index_child_sessions_on_device_digest    (device_digest) UNIQUE
#  index_child_sessions_on_pass_id          (pass_id) UNIQUE
#  index_child_sessions_on_push_token       (push_token) UNIQUE WHERE (push_token IS NOT NULL)
#  index_child_sessions_on_signed_in_by_id  (signed_in_by_id)
#  index_child_sessions_on_token_digest     (token_digest) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => cascade
#  fk_rails_...  (signed_in_by_id => household_members.id) ON DELETE => nullify
#
class ChildSession < ApplicationRecord
  TOKEN_PREFIX = "cvc_".freeze

  audited associated_with: :dependant, only: %i[dependant_id signed_in_by_id signed_in_by_name device_name platform]

  belongs_to :dependant
  belongs_to :signed_in_by, class_name: "HouseholdMember", optional: true
  has_many :cable_tickets, dependent: :delete_all

  encrypts :pass_secret

  enum :platform, { ios: "ios", android: "android" }, validate: { allow_nil: true }

  validates :signed_in_by_name, :token_digest, :device_digest, :pass_id, :pass_secret, presence: true
  validates :push_token, length: { maximum: 4096 }, allow_nil: true

  # Signed out (or replaced): its WebSocket closes.
  after_destroy_commit { Realtime.disconnect(self) }

  def self.token_digest(token) = Digest::SHA256.hexdigest(token.to_s)
  def self.device_digest(device_id) = Digest::SHA256.hexdigest("child-device:#{device_id.to_s.strip}")

  # The session of a Bearer token, or nil.
  def self.for_token(token)
    token = token.to_s
    token.start_with?(TOKEN_PREFIX) ? includes(:dependant).find_by(token_digest: token_digest(token)) : nil
  end

  # A new token for this (unsaved) session; returns it (only its digest is kept).
  def assign_token
    token = "#{TOKEN_PREFIX}#{SecureRandom.urlsafe_base64(32)}"
    self.token_digest = self.class.token_digest(token)
    token
  end

  def assign_pass_key
    self.pass_id = SecureRandom.alphanumeric(12)
    self.pass_secret = SecureRandom.hex(32)
  end

  # Saves the phone's push token (and platform); a token another child session had moves here.
  def register_push!(token, platform: nil)
    token = token.to_s.strip
    raise ApplicationService::Error.new("Send the push token", field_code: "required", field: :push_token, details: { push_token: [ "is missing" ] }) if token.empty?

    transaction do
      self.class.where(push_token: token).where.not(id:).update_all(push_token: nil) # rubocop:disable Rails/SkipsModelValidations
      update!(push_token: token, platform: platform.presence || self.platform)
    end
  end

  def touch_used!
    update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < 5.minutes.ago # rubocop:disable Rails/SkipsModelValidations
  end
end
