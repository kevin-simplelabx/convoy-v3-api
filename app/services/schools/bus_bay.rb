# School Bus Bay (C5): save the card's fields, add / remove a photo (up to 3, images only, resized by the uploader). The FE
# saves on every change; each change stamps updated_by / at. The bay row is made on the first change.
module Schools
  class BusBay
    FIELDS = %i[name street_view_url where_to_wait].freeze

    def self.for(school) = school.bus_bay || school.build_bus_bay

    # The Convoy App "At school" stop (My Stops, task D3a): the saved bay, else "[School] bus bay" with no photos.
    def self.app_card(school)
      bay = school.bus_bay
      { name: bay&.name.presence || SchoolBusBay.placeholder(school), where_to_wait: bay&.where_to_wait, street_view_url: bay&.street_view_url,
        photos: (bay&.photos || []).map { it.decorate.photo_info } }
    end

    def initialize(school:, actor:)
      @school = school
      @actor = actor
    end

    def save(params)
      bay = row
      bay.update!(params.to_h.symbolize_keys.slice(*FIELDS).merge(updated_by: @actor))
      bay
    end

    def add_photo(file)
      raise ApplicationService::Error.new("Choose a photo of the bus bay", details: { photo: [ "is missing" ] }, field: :photo) if file.blank?

      bay = row
      bay.with_lock do
        raise ApplicationService::Error.new("The bus bay already has #{SchoolBusBay::MAX_PHOTOS} photos, the most allowed. Remove one first", details: { photo: [ "limit reached" ] }, field: :photo) if bay.photos.count >= SchoolBusBay::MAX_PHOTOS

        bay.photos.create!(file:, position: (bay.photos.maximum(:position) || -1) + 1)
        bay.update!(updated_by: @actor, updated_at: Time.current)
      end
      bay.reload
    end

    def remove_photo(id)
      bay = @school.bus_bay or raise ActiveRecord::RecordNotFound
      bay.with_lock do
        bay.photos.find(id).destroy!
        bay.update!(updated_by: @actor, updated_at: Time.current)
      end
      bay.reload
    end

    private

    def row = @school.bus_bay || SchoolBusBay.create_or_find_by!(school: @school)
  end
end
