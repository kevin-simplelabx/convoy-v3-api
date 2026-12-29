# The row ids a form sent, for the revision it is saved into (V9-R2). Stops and timings are named by their line already
# (TripRevision#stops_attributes=); a student, photo, bus slot or vehicle type row has another id in each revision, so it is
# found again by what does not change: the student's key, the photo's file and place, the slot number, the vehicle type.
# A row the revision does not have: new when it is to be kept, left out when it is to be removed.
module TripRevisions
  class Ids < ApplicationService
    def initialize(attributes, revision)
      @attrs = attributes.to_h.deep_symbolize_keys
      @revision = revision
    end

    def call
      map(:vehicle_slots_attributes, @revision.vehicle_slots, &:slot_no)
      map(:vehicle_requirements_attributes, @revision.vehicle_requirements, &:vehicle_type_id)
      each_row(@attrs, :runs_attributes) do |run|
        row = @revision.runs.find { it.line_id == run[:id].to_i } or next
        map(:slots_attributes, row.slots, run, &:slot_no)
      end
      each_row(@attrs, :stops_attributes) do |stop|
        row = @revision.stops.find { it.line_id == stop[:id].to_i }
        map(:students_attributes, row ? row.students : [], stop, TripStopStudent, &:key)
        map(:photos_attributes, row ? row.photos : [], stop, Attachment, &PHOTO)
      end
      %i[standby attendant_pickup attendant_dropoff].each do |kind|
        leg = @attrs[:"#{kind}_attributes"] or next
        leg.delete(:id) # one per kind (update_only)
        map(:photos_attributes, @revision.public_send(kind)&.photos || [], leg, Attachment, &PHOTO)
      end
      @attrs
    end

    PHOTO = ->(photo) { [ photo[:file], photo.byte_size, photo.position ] }

    private

    def each_row(attrs, name, &)
      list = attrs[name]
      (list.is_a?(Hash) ? list.values : Array(list)).each(&)
    end

    # The block: what names a row in every revision.
    def map(name, rows, attrs = @attrs, model = rows.klass)
      return unless attrs[name]

      list = attrs[name].is_a?(Hash) ? attrs[name].values : Array(attrs[name])
      foreign = list.filter_map { it[:id].presence&.to_i } - rows.map(&:id)
      sent = foreign.any? ? model.where(id: foreign).index_by(&:id) : {}
      attrs[name] = list.filter_map do |row|
        id = row[:id].presence&.to_i
        next row if id.nil? || sent[id].nil? # its own row, or an id that never existed (refused as before)

        mine = rows.find { |r| yield(r) == yield(sent[id]) }
        next row.merge(id: mine.id) if mine

        row.except(:id) unless ActiveModel::Type::Boolean.new.cast(row[:_destroy])
      end
    end
  end
end
