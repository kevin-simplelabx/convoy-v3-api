# The file for a new vehicle document: an upload, or the file of a finished DocumentRead of the right kind.
module VehicleDocuments
  module SourceFile
    private

    def source_file(file, read, kind)
      return [ file, nil ] if file.present?
      raise ApplicationService::Error.new("Add the file to upload", field: :file) if read.nil?
      return [ read.file_copy, read.done? ? read.data : nil ] if read.kind == kind

      raise ApplicationService::Error.new("That file was read as a #{read.kind.humanize.downcase}, not a #{kind.humanize.downcase}. Upload the right file",
                                          field: :document_read_id)
    end
  end
end
