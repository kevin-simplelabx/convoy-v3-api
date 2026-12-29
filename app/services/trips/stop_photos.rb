# Photos of a trip's stop from the drawer (V9-R2): a photo has no date, so it is put on, or taken off, the stop on every revision
# that still has runs to come (each keeps its own file). Earlier runs keep the photos they had.
module Trips
  class StopPhotos
    def initialize(trip, line_id)
      @stops = TripStop.where(trip_id: trip.id, line_id:).includes(:photos, :trip_revision).to_a
      raise ActiveRecord::RecordNotFound if @stops.empty?

      current = trip.revision_in_force(Date.current)
      coming = @stops.select { |s| (r = s.trip_revision).superseded_at.nil? && (r.valid_from >= Date.current || r.id == current.id) }
      @coming = coming.presence || [ @stops.max_by { it.trip_revision.valid_from } ]
    end

    # The stop shown: today's, else the first to come.
    def stop = @coming.min_by { it.trip_revision.valid_from }

    def share(photo)
      pairs = (@coming - [ stop ]).select { it.photos.size < TripStop::MAX_PHOTOS }.map { |s| [ photo, TripRevisions::Files.copy_row(photo, s) ] }
      TripRevisions::Files.copy(pairs)
    end

    def find(id) = @stops.flat_map(&:photos).find { it.id == id.to_i } || raise(ActiveRecord::RecordNotFound)

    def remove(photo)
      same = @coming.filter_map { |s| s.photos.find { [ it[:file], it.byte_size ] == [ photo[:file], photo.byte_size ] } }
      (same | [ photo ]).each(&:destroy!)
    end
  end
end
