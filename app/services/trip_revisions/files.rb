# The photos of a stop or a place on two revisions (V9-R2): each revision has its own Attachment row and its own file, so
# taking a photo off one never takes it off the other. The row is written with the revision; the file is copied inside the
# storage (disk or S3) after the commit.
module TripRevisions
  module Files
    VERSIONS = [ nil, :thumb ].freeze # AttachmentUploader

    module_function

    def copy_row(attachment, owner)
      row = attachment.dup
      row[:file] = attachment[:file]
      columns = row.attributes.except("id").merge("attachable_id" => owner.id, "created_at" => Time.current, "updated_at" => Time.current)
      Attachment.find(Attachment.insert!(columns, returning: :id).rows.first.first)
    end

    # pairs: [[from, to]] attachments; a row that is gone again by now is left.
    def copy(pairs, storage: Attachments::LegacyMove::Storage.new)
      kept = Attachment.where(id: pairs.map { it.last.id }).pluck(:id).to_set
      pairs.each do |from, to|
        next unless kept.include?(to.id)

        VERSIONS.each { |version| storage.copy(path(from, version), path(to, version)) if storage.exists?(path(from, version)) }
      end
    end

    def path(attachment, version) = File.join(attachment.file.store_dir, [ version, attachment[:file] ].compact.join("_"))
  end
end
