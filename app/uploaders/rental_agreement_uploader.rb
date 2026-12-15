# A vehicle rental agreement: PDF or photo, up to 5 MB.
class RentalAgreementUploader < ApplicationUploader
  def extension_allowlist
    %w[pdf jpg jpeg png webp heic]
  end

  def size_range
    1.byte..5.megabytes
  end
end
