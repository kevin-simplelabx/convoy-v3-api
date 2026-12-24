class AttendantBlueprint < ApplicationBlueprint
  fields :name, :notes
  field(:phone) { |r| PhoneNormalizer.display(r.phone) }
  field(:photo) { |a| a.photo_info }
end
