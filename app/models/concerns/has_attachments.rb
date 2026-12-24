# Files of a record kept in `attachments` (V8-R7), declared once with their rules:
#
#   has_attachments :photos, role: "photo", profile: :image                 # many, ordered by position
#   has_attachments :files, profile: :time_off, limit: 5, counter: :files_count, limit_message: "…"
#   has_attachment :file, profile: :document                                # one, read / written like a mounted uploader
#
# profile: the AttachmentUploader rules (types, size, resize + thumb); limit: checked when a file is added; counter: a
# column of the owner kept up to date; sensitive: true writes a FileAccessLog each time the file is opened.
module HasAttachments
  extend ActiveSupport::Concern

  Spec = Data.define(:profile, :limit, :limit_message, :counter, :sensitive)

  included do
    class_attribute :attachment_specs, instance_writer: false, default: {}
  end

  class_methods do
    def attachment_spec(role) = attachment_specs.fetch(role)

    def has_attachments(name, role: "file", profile:, limit: nil, limit_message: nil, counter: nil, sensitive: false, **options)
      add_attachment_spec(role, profile:, limit:, limit_message:, counter:, sensitive:)
      has_many name, -> { where(role:).order(:position, :id) }, as: :attachable, class_name: "Attachment", inverse_of: :attachable,
                                                                 dependent: :destroy, **options
    end

    # One file: <name> gives its uploader (nil when there is none) and <name>= adds or replaces it (blank removes it), so
    # the record reads as if the file were mounted on it. Preload with with_attached_<name>.
    def has_attachment(name, role: name.to_s, profile:, sensitive: false)
      add_attachment_spec(role, profile:, limit: nil, limit_message: nil, counter: nil, sensitive:)
      association = :"#{name}_attachment"
      has_one association, -> { where(role:) }, as: :attachable, class_name: "Attachment", inverse_of: :attachable,
                                                 dependent: :destroy, autosave: true
      scope :"with_attached_#{name}", -> { includes(association) }

      define_method(name) { public_send(association)&.file }
      define_method(:"#{name}=") do |upload|
        current = public_send(association)
        if upload.blank? then current&.mark_for_destruction
        else (current || public_send(:"build_#{association}")).file = upload
        end
      end
    end

    private

    def add_attachment_spec(role, **rules)
      self.attachment_specs = attachment_specs.merge(role => Spec.new(**rules))
    end
  end

  # The Attachment behind a has_attachment name (Download points its link at it), else nil.
  def attachment_for(mount)
    association = :"#{mount}_attachment"
    public_send(association) if self.class.reflect_on_association(association)
  end
end
