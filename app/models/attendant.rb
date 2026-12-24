# == Schema Information
#
# Table name: attendants
# Database name: primary
#
#  id                   :bigint           not null, primary key
#  discarded_at         :datetime
#  email                :string
#  employer_name        :string
#  employer_phone       :string
#  kind                 :string           default("own"), not null
#  licence_valid_until  :date
#  name                 :string           not null
#  notes                :text
#  phone                :string
#  photo                :string
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  company_id           :bigint           not null
#  employer_operator_id :bigint
#
# Indexes
#
#  index_attendants_kept_on_company_kind_phone  (company_id,kind,phone) WHERE (discarded_at IS NULL)
#  index_attendants_on_company_id               (company_id)
#  index_attendants_on_discarded_at             (discarded_at)
#  index_attendants_on_employer_operator_id     (employer_operator_id) WHERE (employer_operator_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (employer_operator_id => operators.id) ON DELETE => nullify
#
# A bus attendant (crew on school routes and School Runs). V8-D1: `own` (Fleet & People > Crew > Bus Attendants) or
# `managed` (Partners > Managed Bus Attendants: works for a Managed Operator, or a name + office phone typed); mobile
# required and used once per company; email; Bus Attendant Vocational Licence valid until (ending within 60 days =
# `ending`, past = `expired`); usual pick-up / drop-off points (AttendantPlace); files (attachments, PDF or photo, all
# optional): NRIC ×2 (sensitive: only with the company switch `attendant_nric_files`, only `vehicles` users, every link
# and open logged), licence ×2, other ×5. Deleting (discard) purges the files and usual points; saved trips and routes
# keep the name and number.
class Attendant < ApplicationRecord
  include TenantScoped
  audited
  has_associated_audits
  include Discard::Model

  KINDS = %w[own managed].freeze
  LICENCE_ENDING_DAYS = 60
  FILE_ROLES = { "nric" => :nric_files, "licence" => :licence_files, "other" => :other_files }.freeze
  FILE_LIMITS = { "nric" => 2, "licence" => 2, "other" => 5 }.freeze
  FILE_WORDS = { "nric" => "the NRIC", "licence" => "the licence", "other" => "other files" }.freeze

  mount_uploader :photo, ImageUploader

  belongs_to :employer_operator, class_name: "Operator", optional: true
  has_many :places, class_name: "AttendantPlace", inverse_of: :attendant, dependent: :destroy
  has_one :usual_pickup, -> { where(role: "pickup") }, class_name: "AttendantPlace", inverse_of: :attendant
  has_one :usual_dropoff, -> { where(role: "dropoff") }, class_name: "AttendantPlace", inverse_of: :attendant
  FILE_ROLES.each do |role, name|
    has_attachments name, role:, profile: :papers, limit: FILE_LIMITS[role], sensitive: role == "nric",
                          limit_message: "Up to #{FILE_LIMITS[role]} files for #{FILE_WORDS[role]}. Remove one first"
  end

  accepts_nested_attributes_for :usual_pickup, :usual_dropoff, allow_destroy: true, update_only: true

  enum :kind, KINDS.index_by(&:itself), validate: true

  normalizes :phone, :employer_phone, with: PhoneNormalizer::FREE
  normalizes :name, :employer_name, with: -> { it.squish.presence }
  normalizes :email, with: -> { it.strip.downcase.presence }

  validates :name, presence: { message: "Enter the name of the bus attendant" }
  validates :phone, presence: { message: ->(a, _) { "Enter the mobile number, so you and the driver can call #{a.name.presence || 'the attendant'}" } }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, message: ->(a, _) { "Check the email #{a.email}" } }, allow_nil: true
  validate :mobile_not_taken, if: -> { phone.present? && (new_record? || will_save_change_to_phone? || will_save_change_to_discarded_at?) }
  validate :employer_named, if: :managed?
  before_validation :drop_employer, unless: :managed?

  after_discard :purge_details

  scope :licence_known, -> { where.not(licence_valid_until: nil) }

  def self.ransackable_attributes(_auth = nil) = %w[name phone email kind]

  # ok | ending (within 60 days) | expired; nil when no valid-until date is saved.
  def licence_status(today = Date.current)
    return nil unless licence_valid_until
    return "expired" if licence_valid_until < today

    licence_valid_until <= today + LICENCE_ENDING_DAYS ? "ending" : "ok"
  end

  def licence_days_left(today = Date.current) = licence_valid_until && (licence_valid_until - today).to_i

  # Who a managed attendant works for: the Managed Operator's name, else the name typed.
  def employer_label = employer_operator&.name || employer_name

  # The usual point for a pick-up or a drop-off (no usual drop-off: the pick-up point), used to fill a School Run.
  def usual_point(role) = role.to_s == "dropoff" ? usual_dropoff || usual_pickup : usual_pickup

  def files_of(role) = public_send(FILE_ROLES.fetch(role.to_s))

  # A sensitive file opens only while the company switch is on (V8-D1 Q14: off = hidden, kept until deleted).
  def attachment_openable?(attachment) = attachment.role != "nric" || company_nric_files?

  def company_nric_files? = company.attendant_nric_files_enabled?

  private

  def mobile_not_taken
    digits = phone.gsub(/\D/, "")
    other = Attendant.kept.where.not(id:).where("regexp_replace(phone, '\\D', '', 'g') = ?", digits).order(:id).first
    return unless other

    list = other.managed? ? "Managed Bus Attendants" : "Bus Attendants"
    errors.add(:phone, :attendant_mobile_taken,
               message: "#{PhoneNormalizer.display(phone)} is already the number of #{other.name} in #{list}. Use that record, or check the number")
  end

  def employer_named
    if employer_operator
      errors.add(:employer_operator_id, :invalid, message: "Pick a Managed Operator, or type who #{name} works for") unless employer_operator.managed? && employer_operator.kept?
    elsif employer_name.blank?
      errors.add(:employer_name, :blank, message: "Pick who #{name.presence || 'the attendant'} works for, or type the name")
    end
  end

  def drop_employer
    self.employer_operator = nil
    self.employer_name = nil
    self.employer_phone = nil
  end

  # Deleted: the files (NRIC first of all) and the usual points go at once, from storage too; trips keep their copy.
  def purge_details
    transaction do
      FILE_ROLES.each_value { |name| public_send(name).each(&:destroy!) }
      places.each(&:destroy!)
    end
    remove_photo!
    update_column(:photo, nil)
  end
end
