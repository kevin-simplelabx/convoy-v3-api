# Shared by own drivers (Driver) and drivers of managed operators (OperatorDriver): invited with a name and mobile,
# they answer in the Convoy Driver app (an admin records the answer for now).
#   pending  → active (accept) | declined (decline, or expire: not answered within REQUEST_HOURS, shown as Expired)
#   active   → past (remove)
#   declined, past → pending (invite again)
# The mobile is stored in E.164 (+6591234567) and can only change while the invite is pending; it is unique among
# drivers who are pending or active. Each send is kept in driver_invites (SMS recorded, not sent yet).
# The person behind the record is a DriverAccount (the app sign-in), linked by mobile number: at once when the account
# exists, else when that mobile first signs in to the app.
module InvitedDriver
  extend ActiveSupport::Concern

  STATUSES = %w[pending active declined past].freeze
  # A connection request (invite) can be answered for this long, then it is declined by itself.
  REQUEST_HOURS = 48

  included do
    include AASM
    include Discard::Model

    mount_uploader :photo, ImageUploader
    mount_uploader :display_photo, ImageUploader

    belongs_to :last_vehicle, class_name: "Vehicle", optional: true
    belongs_to :driver_account, optional: true
    belongs_to :display_set_by, class_name: "User", optional: true
    belongs_to :requested_by, class_name: "User", optional: true
    has_many :invites, -> { order(:created_at) }, as: :invitable, class_name: "DriverInvite", dependent: :destroy
    has_one :kyc_profile, as: :driver, class_name: "DriverKycProfile", dependent: :destroy

    enum :status, STATUSES.index_by(&:itself), validate: true

    aasm column: :status, enum: true, whiny_persistence: true do
      state :pending, initial: true
      state :active, :declined, :past

      event(:accept) { transitions from: :pending, to: :active, after: :mark_joined }
      event(:decline) { transitions from: :pending, to: :declined, after: :mark_responded }
      event(:expire) { transitions from: :pending, to: :declined, after: :mark_expired }
      event(:remove) { transitions from: :active, to: :past, after: :mark_left }
      event(:reinvite) { transitions from: %i[declined past], to: :pending, after: :mark_invited }
    end

    normalizes :phone, with: PhoneNormalizer

    validates :name, :phone, presence: true
    validates :phone, phone: { possible: true, allow_blank: true }
    validate :phone_unique_while_live
    validate :phone_locked, on: :update

    # Set by DriverApp::ChangeMobile: the driver changed their number in the app, so the company's record follows.
    attr_accessor :phone_changed_by_driver

    before_create { self.invited_at ||= Time.current }
    before_save :set_expiry, if: -> { pending? && (new_record? || will_save_change_to_invited_at? || will_save_change_to_status?) }
    before_save :link_driver_account, if: :will_save_change_to_phone?

    scope :live, -> { kept.where(status: %w[pending active]) }
    scope :request_due, ->(now = Time.current) { kept.pending.where(expires_at: ..now) }
  end

  # Tab counts: { pending:, active:, declined:, past: } (every tab present).
  class_methods do
    def tab_counts = STATUSES.index_with(0).merge(kept.group(:status).count).symbolize_keys
  end

  # Customer-facing copy set by the company: { name, photo } or nil to clear.
  def set_display!(name:, photo:, remove_photo:, user:)
    self.display_name = name.to_s.strip.presence
    self.display_photo = photo if photo.present?
    remove_display_photo! if ActiveModel::Type::Boolean.new.cast(remove_photo)
    clear = display_name.nil? && display_photo.blank?
    assign_attributes(display_set_by: clear ? nil : user, display_set_at: clear ? nil : Time.current)
    save!
  end

  # The driver's own Preferred Name (their app account), shown beside the full name in Convoy OS. Load driver_account to avoid N+1.
  def preferred_name = driver_account&.preferred_name

  # What this company's customers see: its Display Name, else the first name the driver shared (V3 G4). The Display Name is
  # on this company's record only, so another company never sees it.
  def customer_name = (display_set_at && display_name.presence) || name.to_s.split.first

  def phone_display = Phonelib.parse(phone).then { |p| p.valid? ? p.international : phone }

  # Convoy suspended the person's Driver account (Sign-ups): the company sees it on the driver and cannot give them new
  # work. Load driver_account to avoid N+1.
  def account_suspended? = driver_account&.suspended? || false

  # The request ran out without an answer: declined by the clock (the company sees Expired).
  def expired? = declined? && expired_at.present?

  # Record an invite (or a resend) to the driver's mobile; the app shows it as a connection request.
  def record_invite!(kind:, user:, message:)
    update_columns(requested_by_id: user.id) if user && requested_by_id != user.id # rubocop:disable Rails/SkipsModelValidations
    invites.create!(company_id:, kind:, phone:, message:, sent_by: user).tap { DriverApp::ConnectionRequests.sent(self) }
  end

  private

  def mark_responded = self.responded_at = Time.current

  def mark_expired
    mark_responded
    self.expired_at = responded_at
  end

  # 48 hours from the invite; a driver put back to pending without a new invited_at starts a fresh 48 hours.
  def set_expiry
    from = new_record? || will_save_change_to_invited_at? ? invited_at : nil
    self.expires_at = (from || Time.current) + REQUEST_HOURS.hours
  end

  def mark_joined
    mark_responded
    assign_attributes(joined_at: responded_at, left_at: nil)
  end

  def mark_left
    mark_responded
    self.left_at = responded_at
  end

  def link_driver_account
    self.driver_account = DriverAccount.find_by(phone:)
  end

  def mark_invited
    assign_attributes(invited_at: Time.current, responded_at: nil, joined_at: nil, left_at: nil, expired_at: nil)
  end

  def phone_unique_while_live
    return if phone.blank? || discarded? || !(pending? || active?)

    dup = self.class.live.where(phone:).where.not(id:).first
    errors.add(:phone, :taken, message: "#{phone_display} is already used by #{dup.name}. Enter a different mobile number") if dup
  end

  def phone_locked
    return if phone_changed_by_driver

    errors.add(:phone, "Only the driver can change this mobile number, in the Convoy Driver app") if phone_changed? && status_was != "pending"
  end
end
