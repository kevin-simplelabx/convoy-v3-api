# The one uploader of Attachment (V8-R7). The rules come from the profile the owner declared (HasAttachments):
# documents and attendant papers keep the file as sent; photos are resized (1280 px, or 1200 px wide for a bus bay) with a 320 px thumb.
class AttachmentUploader < ApplicationUploader
  include CarrierWave::MiniMagick

  PROFILES = {
    document: { extensions: DocumentUploader::EXTENSIONS },
    time_off: { extensions: %w[pdf jpg jpeg png webp heic gif], max: 5.megabytes },
    time_change: { extensions: %w[pdf jpg jpeg png webp heic gif doc docx], max: 5.megabytes },
    image: { extensions: ImageUploader::EXTENSIONS, image: true, fit: [ 1280, 1280 ] },
    bus_bay: { extensions: ImageUploader::EXTENSIONS, image: true, fit: [ 1200, nil ] },
    # Bus attendant papers (V8-D1): a PDF or a photo, kept as sent (no resize, no thumb: an NRIC is never copied).
    papers: { extensions: %w[pdf jpg jpeg png webp heic], types: [ %r{image/}, %r{application/pdf} ], max: 10.megabytes },
    # Place photos of an attendant's usual points: JPG or PNG, like Stop Details.
    place_photo: { extensions: %w[jpg jpeg png], image: true, fit: [ 1280, 1280 ] }
  }.freeze

  process :fit, if: :image?

  version :thumb, if: :image? do
    process resize_to_fill: [ 320, 320 ]
  end

  def extension_allowlist = rules[:extensions]
  def content_type_allowlist = image? ? [ %r{image/} ] : rules[:types]
  def size_range = 1.byte..rules.fetch(:max, 10.megabytes)

  private

  def rules = PROFILES.fetch(model.profile)
  def image?(_file = nil) = rules[:image].present?
  def fit = resize_to_limit(*rules[:fit])
end
