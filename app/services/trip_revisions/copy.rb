# A new revision of a trip with everything an old one has (V9-R2): the same lines, student keys, slot numbers and prices, new
# rows. Copies are not audited row by row (the revision is, and the edit that follows on it).
#   Copy.call(revision, valid_from:, one_day: false, user:) → TripRevision, with `copied_files`: [[from, to]] attachments whose
#   files the caller copies once it knows the revision stays (Files.copy, after the commit).
module TripRevisions
  class Copy < ApplicationService
    ROWS = [ TripStop, TripStopStudent, TripRun, TripRunSlot, TripRunTime, TripRunGroup, TripLeg, TripStandby, TripAttendantPickup, TripAttendantDropoff,
             TripVehicleSlot, TripVehicleRequirement, TripPriceCell, Attachment ].freeze

    def initialize(revision, valid_from:, one_day: false, user: nil)
      @old = revision
      @new = revision.dup
      @new.assign_attributes(valid_from:, one_day:, created_by: user, superseded_at: nil)
      @files = []
    end

    def call
      TripRevision.transaction do
        @new.save!(validate: false)
        self.class.quietly { rows }
      end
      @new.reload.tap { it.copied_files = @files }
    end

    def self.quietly(&block) = ROWS.select { it.respond_to?(:without_auditing) }.reduce(block) { |inner, model| -> { model.without_auditing(&inner) } }.call

    private

    def rows
      stops = @old.stops.to_h { [ it.id, copy(it) ] }
      @old.stops.each { |s| s.students.each { |st| copy(st, trip_stop_id: stops[s.id].id, trip_revision: nil) } }
      groups = @old.run_groups.to_h { [ it.id, copy(it) ] }
      runs = @old.runs.to_h { [ it.id, copy(it) ] }
      @old.runs.each do |r|
        r.slots.each { copy(it, trip_run_id: runs[r.id].id, trip_run_group_id: groups[it.trip_run_group_id]&.id, trip_revision: nil) }
        r.times.each { copy(it, trip_run_id: runs[r.id].id, trip_stop_id: stops[it.trip_stop_id].id, trip_revision: nil) }
      end
      legs = @old.legs.to_h { [ it, copy(it) ] }
      (@old.vehicle_slots + @old.vehicle_requirements).each { copy(it) }
      @old.price_cells.each { copy(it, trip_run_id: runs[it.trip_run_id]&.id) }
      @old.stops.each { files(it, stops[it.id]) }
      legs.each { |old, new| files(old, new) }
    end

    def copy(row, trip_revision: @new, **attrs)
      new = row.dup
      new.association(:trip_revision).target = trip_revision if trip_revision
      new.trip_revision_id = trip_revision.id if trip_revision
      new.assign_attributes(attrs)
      new.save!(validate: false)
      new
    end

    def files(old, new) = old.photos.each { @files << [ it, Files.copy_row(it, new) ] }
  end
end
