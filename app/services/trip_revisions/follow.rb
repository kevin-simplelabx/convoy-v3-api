# A route changed from today reaches the runs already on the road (V9-R2, C6): their pointer moves to the new revision, so
# the Driver app and the live screens show the new stops. Never their time, bus, driver, price or anything recorded.
# - Which runs: the trip's runs of the day that started, or whose start has passed, and are not over.
# - What the driver did is stored by the stop's place in the list, so it follows its stop (by line) to its new place.
# - A stop already ticked that the new route no longer has: the run keeps the old route (nothing recorded is lost), unless
#   the revision was edited in place (a one-off trip): then only that stop's record goes with it.
#   follow = Follow.new(trip, date) before the edit; follow.call(revision) after it → { moved: [ids], kept: [ids] }
module TripRevisions
  class Follow
    def initialize(trip, date = Date.current, now: Time.current)
      @runs = date == now.to_date ? on_the_road(trip, date, now) : []
      @before = @runs.to_h { [ it.id, lines(it) ] }
    end

    def call(revision)
      moved, kept = @runs.partition { move(it, revision) }
      Realtime.runs_changed(moved) if moved.any?
      { moved: moved.map(&:id), kept: kept.map(&:id) }
    end

    private

    def on_the_road(trip, date, now)
      TripOccurrence.where(trip_id: trip.id, date:, status: "scheduled", ended_at: nil).where("starts_at <= :now OR started_at IS NOT NULL", now:)
                    .includes(trip_revision: %i[stops runs]).to_a
    end

    # The stops' lines in the order the run drives them.
    def lines(occ, revision = occ.trip_revision)
      run = occ.trip_run_id && revision.runs.find { it.line_id == occ.trip_run_id }
      return if occ.trip_run_id && run.nil?

      revision.stops_in(run ? run.direction : 1).map(&:line_id)
    end

    def move(occ, revision)
      before = @before[occ.id]
      after = lines(occ, revision) or return false
      place = before.each_with_index.to_h { |line, i| [ i, after.index(line) ] }
      same = occ.trip_revision_id == revision.id
      return false if !same && recorded(occ).any? { place[it].nil? }

      shift(occ, place) unless place.all? { |old, new| old == new }
      TripOccurrence.where(id: occ.id, date: occ.date).update_all([ "trip_revision_id = ?, lock_version = lock_version + 1, updated_at = ?", revision.id, Time.current ]) unless same
      true
    end

    # [model, column] of every place recorded on a run.
    PLACES = [ [ OccurrenceStopEvent, :position ], [ OccurrencePassenger, :board_position ], [ OccurrencePassenger, :alight_position ],
               [ OccurrencePassengerEvent, :position ] ].freeze

    def recorded(occ) = PLACES.flat_map { |model, column| of_run(model, occ).where.not(column => nil).distinct.pluck(column) }.uniq

    # Through negative numbers: one place per stop is unique on the run.
    def shift(occ, place)
      gone = place.select { |_, new| new.nil? }.keys
      of_run(OccurrenceStopEvent, occ).where(position: gone).delete_all if gone.any?
      PLACES.each do |model, column|
        rows = of_run(model, occ)
        place.each { |old, new| rows.where(column => old).update_all(column => new.nil? ? nil : -new - 1) unless model == OccurrenceStopEvent && new.nil? }
        rows.where("#{column} < 0").update_all("#{column} = -#{column} - 1")
      end
    end

    def of_run(model, occ) = model.where(occurrence_id: occ.id, occurrence_date: occ.date)
  end
end
