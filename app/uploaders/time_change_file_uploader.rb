# Why a run's time changed for one date (V5-A2): a photo, PDF or Word file, up to 5 MB.
class TimeChangeFileUploader < ApplicationUploader
  def extension_allowlist
    %w[pdf jpg jpeg png webp heic gif doc docx]
  end

  def size_range
    1.byte..5.megabytes
  end
end
