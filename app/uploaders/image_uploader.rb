# Photos (vehicles, stops, standby areas, avatars, logos): resized to 1280 px, with a 320 px thumb.
class ImageUploader < ApplicationUploader
  include CarrierWave::MiniMagick

  EXTENSIONS = %w[jpg jpeg png webp heic].freeze

  process :fit

  version :thumb do
    process resize_to_fill: [ 320, 320 ]
  end

  def extension_allowlist = EXTENSIONS

  def content_type_allowlist
    [ %r{image/} ]
  end

  private

  # The size kept; an uploader with its own rule (e.g. width only) overrides it.
  def fit
    resize_to_limit(1280, 1280)
  end
end
