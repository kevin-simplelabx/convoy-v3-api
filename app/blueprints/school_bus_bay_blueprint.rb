# School Bus Bay card (C5). A school with none saved yet answers an unsaved bay: every field null, set false ("Not set yet.
# The Convoy App shows the school name only until it is."). placeholder = "[School] bus bay" (the Name field's placeholder).
class SchoolBusBayBlueprint < Blueprinter::Base
  fields :school_id, :name, :street_view_url, :where_to_wait, :updated_at

  field(:placeholder) { |b| SchoolBusBay.placeholder(b.school) }
  field(:photos) { |b| b.photos.map { |p| { id: p.id, position: p.position }.merge(p.decorate.file_info(:photo, versions: [ :thumb ])) } }
  field(:max_photos) { SchoolBusBay::MAX_PHOTOS }
  field(:can_add_photo) { |b| b.photos.size < SchoolBusBay::MAX_PHOTOS }
  field(:set, &:set?)
  field(:updated_by) { |b| b.updated_by&.name }
  field(:updated_at) { |b| b.updated_at if b.persisted? }
end
