# Why a driver is away (V5-B1): a photo or PDF, up to 5 MB.
class TimeOffFileUploader < ApplicationUploader
  def extension_allowlist
    %w[pdf jpg jpeg png webp heic gif]
  end

  def size_range
    1.byte..5.megabytes
  end
end
