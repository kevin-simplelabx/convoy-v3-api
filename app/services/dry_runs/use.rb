# Put what a dry run collected to use on the original trip (V4-D3). Each action changes the trip through Trips::Save, so it
# is validated, audited, and the Scheduler's runs follow; the dry run remembers it (used_at / note_used_at / times_used_at).
#   photo      a driver's photo becomes the first photo of the original stop; at most TripStop::MAX_PHOTOS stay (the oldest go)
#   note       the driver's note is added to the original stop's driver note (a new line)
#   times      School Run: every stop time follows the dry run from the first pick-up (and the trip's start / end follow the
#              first / last stop); other trips: end time = start + the minutes driven; shuttles are refused
# Each stop / photo can be used once. A stop with no original (made from New Trip, trip deleted, stop removed) can't be used.
module DryRuns
  class Use < ApplicationService
    ACTIONS = %w[photo note times].freeze

    def initialize(dry:, user:, action:, id: nil)
      @dry = dry
      @user = user
      @action = action.to_s
      @id = id
    end

    def call
      raise Error, "Unknown action" unless ACTIONS.include?(@action)

      TripDryRun.transaction do
        @dry.lock!
        @record = Record.new(DryRunsQuery.new.find(@dry.id))
        raise Error.new("The original trip is no longer in the Scheduler", code: "source_gone") unless @record.source

        @source = Trip.kept.includes(stops: %i[students photos]).find(@record.source.id)
        send(@action) # one of ACTIONS
      end
    end

    private

    def photo
      mine = @dry.photos.find(@id)
      raise Error.new("This photo is already used", code: "already_used") if mine.used_at
      stop = source_stop!(mine.trip_stop_id)

      existing = stop.photos.to_a
      kept = existing.first(TripStop::MAX_PHOTOS - 1)
      photos = [ { position: 0, photo: upload(mine) } ] + kept.each_with_index.map { |p, i| { id: p.id, position: i + 1 } } +
               (existing - kept).map { { id: it.id, _destroy: true } }
      save!(stops_attributes: [ { id: stop.id, photos_attributes: photos } ])
      mine.update!(used_at: Time.current)
    end

    def note
      result = @dry.stop_results.find_by(trip_stop_id: @id)
      raise Error, "This stop has no note" if result.nil? || result.note.blank?
      raise Error.new("This note is already copied", code: "already_used") if result.note_used_at

      stop = source_stop!(result.trip_stop_id)
      text = [ stop.driver_note.to_s.strip.presence, result.note ].compact.join("\n")
      save!(stops_attributes: [ { id: stop.id, driver_note: text } ])
      result.update!(note_used_at: Time.current)
    end

    def times
      raise Error.new("A shuttle timetable is changed in the trip form", code: "shuttle") if @source.corporate_shuttle?
      raise Error, "No drive time yet: the driver has not driven the first and last stop" unless @record.driven_minutes

      save!(@source.school_run? ? school_run_times : end_time_only)
      @dry.update!(times_used_at: Time.current)
    end

    # end = start + the minutes driven. A trip with times at its stops (Ad Hoc) takes its end from the last stop's time, so that
    # stop moves too (and the save refuses it if an earlier stop's time would then be later).
    def end_time_only
      ends = @source.start_time + @record.driven_minutes
      last = @source.stops_in(1).reject(&:waypoint?).last
      { end_time: ends, **(last&.scheduled_time ? { stops_attributes: [ { id: last.id, scheduled_time: ends } ] } : {}) }
    end

    # Every stop that has a driven time takes it, counted from the first pick-up (the first stop keeps its own time).
    def school_run_times
      driven = @record.stops.select { it.arrived_min && source_stop_of(it) }
      raise Error, "None of the stops is on the original trip any more" if driven.empty?

      first = driven.first
      base = source_stop_of(first).scheduled_time || @source.start_time
      stops = driven.to_h { [ source_stop_of(it).id, base + (it.arrived_min - first.arrived_min) ] }
      ends = @source.stops_in(1).reject(&:waypoint?).then { [ it.first, it.last ] }
      { stops_attributes: stops.map { |id, time| { id:, scheduled_time: time } },
        start_time: stops[ends.first.id], end_time: stops[ends.last.id] }.compact
    end

    def source_stop_of(row) = @record.source_stop_of(row.stop)&.then { |s| @source.stops.find { it.id == s.id } }

    def source_stop!(dry_stop_id)
      row = @record.stops.find { it.stop.id == dry_stop_id }
      source_stop_of(row) or raise Error.new("This stop is not on the original trip any more", code: "source_gone")
    end

    def save!(attributes)
      Trips::Save.call(trip: @source, attributes:, user: @user)
    end

    # The dry run's stored file as an upload, the way the trip form sends one.
    def upload(mine)
      ext = mine.photo.file.extension.presence || "jpg"
      file = Tempfile.new([ "dry-run-photo", ".#{ext}" ], binmode: true)
      file.write(mine.photo.read)
      file.rewind
      ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: "dry-run-stop.#{ext}", type: mine.photo.content_type)
    end
  end
end
