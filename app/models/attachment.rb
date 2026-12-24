# == Schema Information
#
# Table name: attachments
# Database name: primary
#
#  id                         :bigint           not null, primary key
#  attachable_type            :string           not null
#  byte_size                  :bigint
#  caption                    :string
#  content_type               :string
#  file                       :string           not null
#  name                       :string
#  position                   :integer          default(0), not null
#  role                       :string           not null
#  sensitive                  :boolean          default(FALSE), not null
#  created_at                 :datetime         not null
#  updated_at                 :datetime         not null
#  attachable_id              :bigint           not null
#  company_id                 :bigint           not null
#  uploaded_by_client_user_id :bigint
#  uploaded_by_id             :bigint
#
# Indexes
#
#  index_attachments_on_attachable_role             (attachable_type,attachable_id,role)
#  index_attachments_on_company_id                  (company_id)
#  index_attachments_on_uploaded_by_client_user_id  (uploaded_by_client_user_id) WHERE (uploaded_by_client_user_id IS NOT NULL)
#  index_attachments_on_uploaded_by_id              (uploaded_by_id) WHERE (uploaded_by_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (uploaded_by_client_user_id => client_users.id) ON DELETE => nullify
#  fk_rails_...  (uploaded_by_id => users.id) ON DELETE => nullify
#
# An uploaded file or photo of a record (V8-R7): booking / trip files, time off and time change files, school payout
# files, report / stop / standby / bus bay photos, and the file of an insurance document, log card, handover photo or dry
# run photo. The owner declares it with HasAttachments (role, profile, limit, sensitive); the profile picks the
# AttachmentUploader rules. Files are private (signed link, Download); opening a sensitive one writes a FileAccessLog.
class Attachment < ApplicationRecord
  include TenantScoped
  include ActorStamp
  audited associated_with: :attachable

  belongs_to :attachable, polymorphic: true
  actor_stamp :uploaded
  has_many :access_logs, class_name: "FileAccessLog", dependent: :nullify

  mount_uploader :file, AttachmentUploader

  before_validation :fill_from_owner, on: :create
  before_save :keep_file_details, if: -> { file.cached? }
  validates :file, :role, presence: true
  validate :within_limit, on: :create
  after_create { count_on_owner(1) }
  after_destroy { count_on_owner(-1) }

  # The uploader's rules depend on the owner and role, which Rails sets after the given attributes when a record is built
  # through an association (photos.new(file:)), so the file waits until both are known.
  def file=(upload)
    return super if attachable_type && role

    @pending_file = upload
  end
  after_initialize { self.file = @pending_file.tap { @pending_file = nil } if @pending_file }

  # The trip form sends stop / standby photos as `photo` (photos_attributes: [{ photo }]).
  def photo=(upload)
    self.file = upload
  end

  # The owner can hide a file for now (V8-D1: NRIC files while the company switch is off): no link opens it.
  def openable? = attachable.try(:attachment_openable?, self) != false

  def spec = attachable_type.constantize.attachment_spec(role)
  def profile = spec.profile

  private

  def fill_from_owner
    self.company_id ||= attachable.try(:company_id) || attachable.try(:attachment_company_id)
    self.sensitive = true if spec.sensitive
  end

  def keep_file_details
    self.name = file.filename unless name_changed?
    self.content_type = file.content_type
    self.byte_size = file.size
  end

  def within_limit
    return if spec.limit.nil? || attachable.nil?
    return if Attachment.where(attachable:, role:).count < spec.limit

    errors.add(:base, spec.limit_message || "Up to #{spec.limit} files. Remove one, then add this file")
  end

  def count_on_owner(by)
    return unless (column = spec.counter)

    attachable_type.constantize.update_counters(attachable_id, column => by)
    return unless association(:attachable).loaded? && attachable

    attachable[column] += by
    attachable.clear_attribute_changes([ column ])
  end
end
