# Documents (trip attachments, route lists, invoices, log cards): PDF, images, spreadsheets, Word, CSV.
class DocumentUploader < ApplicationUploader
  EXTENSIONS = %w[pdf jpg jpeg png webp heic xlsx xls csv doc docx txt].freeze

  def extension_allowlist = EXTENSIONS
end
