# School Bus Bay photos (C5): images only, shrunk to 1200 px wide (the height follows), with a 320 px thumb.
class BusBayPhotoUploader < ImageUploader
  private

  def fit
    resize_to_limit(1200, nil)
  end
end
