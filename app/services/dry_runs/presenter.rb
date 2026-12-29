# JSON of the Dry Runs page (V4-D3): `row` for the list, `detail` for a dry run's record.
module DryRuns
  module Presenter
    SHUTTLE_MESSAGE = "A shuttle timetable is changed in the trip form".freeze

    module_function

    def row(dry)
      trip = dry.trip
      { id: dry.id, trip_id: trip.id, occurrence_id: dry.occurrence_id, date: dry.occurrence_date, start_time: Clock.hm(dry.occurrence_start_time),
        due_at: dry.due_at, trip_code: trip.trip_id_on(dry.occurrence_date), title: trip.title, source_trip: source(dry),
        stops_count: dry.stops_count, goal: dry.goal, goal_name: dry.goal_name, vehicle: vehicle(dry), driver_name: dry.driver_label,
        status: dry.status_key, status_name: DryRunsQuery::STATUSES.fetch(dry.status_key),
        photos: { taken: dry.photos_taken, asked: dry.photos_asked }, done_at: dry.done_at, results_updated_at: dry.results_updated_at }
    end

    def detail(dry)
      record = Record.new(dry)
      row(dry).merge(
        end_time: Clock.hm(dry.occurrence_end_time), note: dry.note, briefed_at: dry.briefed_at,
        drive_time: { driven_minutes: record.driven_minutes, planned_minutes: record.planned_minutes, estimated: record.estimated? },
        stops: record.stops.map { stop(record, it) }, uses: uses(record)
      )
    end

    def source(dry)
      src = dry.source_trip
      return nil unless src

      { id: src.id, title: src.title, kind: src.kind, trip_code: src.trip_id_on(dry.occurrence_date), deleted: src.discarded? }
    end

    def vehicle(dry) = dry.vehicle_ref_id && { id: dry.vehicle_ref_id, plate: dry.vehicle_plate }

    def stop(record, row)
      src = record.source_stop_of(row.stop)
      { current: Clock.hm(record.current_min(row)), driven: Clock.hm(row.arrived_min), prefill: Clock.hm(record.prefill_times[row.stop.line_id]), stop_id: row.stop.line_id, number: row.number, name: row.stop.name, address: row.stop.address,
        planned: Clock.hm(row.planned_min), estimated: record.estimated?, arrived: Clock.hm(row.arrived_min), departed: Clock.hm(row.departed_min),
        skipped: row.skipped, diff_minutes: row.diff, diff_state: row.diff_state, leg_minutes: row.leg,
        photo_asked: row.stop.photo_asked, photo: photo(row.photo, src), miss_reason: row.result&.miss_reason,
        note: row.note, note_used_at: row.result&.note_used_at,
        can_use_note: src.present? && row.note.present? && row.result.note_used_at.nil?,
        source_photos: src&.photos&.size }
    end

    def photo(photo, source_stop)
      return nil unless photo

      photo.decorate.file_info(:photo, versions: [ :thumb ]).merge(id: photo.id, taken_at: photo.taken_at, used_at: photo.used_at,
                                                                  can_use: source_stop.present? && photo.used_at.nil?)
    end

    # Check the End Time (every kind but School Run and shuttle): the trip's start (read only), its end now and the one the dry run suggests.
    def end_time(record, kind)
      return nil unless kind == "end_time"

      start = record.source.start_time
      { start: Clock.hm(start), current: Clock.hm(record.source.end_time), prefill: record.driven_minutes && Clock.hm(start + record.driven_minutes) }
    end

    # What the "use" buttons on the record may do. times_kind: school_run (every stop time) | end_time | shuttle (refused).
    def uses(record)
      kind = record.shuttle? ? "shuttle" : record.school_run? ? "school_run" : "end_time" if record.source
      { source_gone: record.source.nil?, times_kind: kind, times_used_at: record.dry.times_used_at, end_time: end_time(record, kind),
        can_use_times: record.source.present? && !record.shuttle? && record.driven_minutes.present?,
        times_message: record.shuttle? && record.dry.done_at ? SHUTTLE_MESSAGE : nil }
    end
  end
end
