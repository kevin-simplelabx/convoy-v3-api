# The fields every place on a map shares (V8-R3, prototype PlaceDetails): its own name, `address`, `lat` / `lng` (the
# exact spot, where the bus stops), the place picked from the search (`place_name`, `place_lat`, `place_lng`,
# `place_address`: Reset Pin goes back to it), `address_by_hand` (a typed address stays when the pin moves) and its
# notes. Places stay in their own tables (trip stops, standby areas, booking points; later attendant places); only the
# fields, rules and JSON are shared (PlaceBlueprint). The API reads and writes the picked place as `place {name, lat, lng,
# address}`. Never look a place up again by its name once it has lat / lng (V8-C1).
#
# Notes: one note column (the driver's), or two (`second_note:`, e.g. riders on a stop) kept as one note until split
# (V8-C1): `notes_split` false saves the same text in both; true keeps two. A driver's note never reaches the second
# reader by itself (sync_place_notes).
module PlaceFields
  extend ActiveSupport::Concern

  PLACE_COLUMNS = %w[place_name place_lat place_lng place_address].freeze
  # The columns that say where a place is, copied as one (approval, dry runs, route lists). Its name and notes are not.
  WHERE = %w[address lat lng address_by_hand].concat(PLACE_COLUMNS).freeze
  # Permitted params (`notes_split` only where there are two notes).
  PARAMS = [ :address_by_hand, { place: %i[name lat lng address] } ].freeze

  included do
    class_attribute :place_note_columns, instance_writer: false, default: [ "note" ]

    normalizes :place_name, :place_address, with: -> { it.strip.presence }

    validates :lat, numericality: { in: -90..90 }, allow_nil: true
    validates :lng, numericality: { in: -180..180 }, allow_nil: true
    validates :place_lat, numericality: { in: -90..90 }, allow_nil: true
    validates :place_lng, numericality: { in: -180..180 }, allow_nil: true
    validate :place_pins_whole
  end

  class_methods do
    # note: the driver's note column; second_note: the other reader's (nil = one note only).
    def place_notes(note, second_note = nil)
      self.place_note_columns = [ note.to_s, second_note&.to_s ].compact
      return unless second_note

      before_validation :sync_place_notes
    end

    def two_notes? = place_note_columns.size == 2
  end

  def place
    return nil if place_name.nil? && place_lat.nil?

    { name: place_name, lat: place_lat&.to_f, lng: place_lng&.to_f, address: place_address }
  end

  # { name, lat, lng, address }; blank = no place picked (the name was emptied, or a typed name with no place).
  def place=(value)
    value = value.to_unsafe_h if value.respond_to?(:to_unsafe_h)
    value = value.to_h.with_indifferent_access if value.respond_to?(:to_h) && value.present?
    value = {} if value.blank?
    self.place_name = value[:name]
    self.place_lat = value[:lat].presence
    self.place_lng = value[:lng].presence
    self.place_address = value[:address]
  end

  def pin = lat && lng ? [ lat.to_f, lng.to_f ] : nil
  def place_pin = place_lat && place_lng ? [ place_lat.to_f, place_lng.to_f ] : nil
  # The pin was moved off the place picked (the form shows Reset Pin).
  def pin_moved? = !place_pin.nil? && pin != place_pin

  # The where-columns, to copy this place to another record (a stop from a booking point, a dry run stop...).
  def place_where = WHERE.select { has_attribute?(it) }.index_with { self[it] }

  def notes_split=(value)
    @notes_split_given = true
    super
  end

  private

  def place_pins_whole
    errors.add(:lat, "Give the pin as both a latitude and a longitude") if lat.nil? != lng.nil?
    errors.add(:place, "Give the place picked as both a latitude and a longitude") if place_lat.nil? != place_lng.nil?
  end

  # One note (not split): the second reader gets the same text. Without notes_split in the request: a new place with
  # different notes (an old form, a copy with only a driver's note) is split, so a driver's note never reaches riders; on
  # a saved one-note place a change to the driver's note is the one note, a change to the other one splits it.
  def sync_place_notes
    first, second = place_note_columns
    differ = self[first].to_s.strip != self[second].to_s.strip
    unless @notes_split_given
      return if notes_split?
      return self.notes_split = true if differ && (new_record? || attribute_changed?(second))
    end
    return if notes_split?

    text = self[first].presence || self[second]
    self[first] = text
    self[second] = text
  end
end
