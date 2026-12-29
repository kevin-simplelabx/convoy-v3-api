# Put what a dry run collected to use on the original trip (V4-D3). Each action changes the trip through Trips::SaveFrom, so it
# is validated, audited, and the Scheduler's runs follow; the dry run remembers it (used_at / note_used_at / times_used_at).
#   photo      a driver's photo becomes the first photo of the original stop; at most TripStop::MAX_PHOTOS stay (the oldest go)
#   note       the driver's note is added to the original stop's driver note (a new line)
#   times      School Run: every stop time follows the dry run from the first pick-up (and the trip's start / end follow the
#              first / last stop); other trips: end time = start + the minutes driven; shuttles are refused.
#              V5-B2: the admin may edit first. `stop_times [{ stop_id, time }]` (School Run: every point, plain HH:MM, each the same
#              or later than the one before; stop_id = the dry run's stop id) or `end_time` (other kinds, after the start) are saved
#              as sent; without either the driven times are used as before.
# Each stop / photo can be used once. A stop with no original (made from New Trip, trip deleted, stop removed) can't be used.
module DryRuns
  class Use < ApplicationService
    ACTIONS = %w[photo note times].freeze

    def initialize(dry:, user:, action:, id: nil, stop_times: nil, end_time: nil)
      @dry = dry
      @user = user
      @action = action.to_s
      @id = id
      @stop_times = stop_times
      @end_time = end_time
    end

    def call
      raise Error.new("Pick what to copy from the dry run", field: :action) unless ACTIONS.include?(@action)

      TripDryRun.transaction do
        @dry.lock!
        @record = Record.new(DryRunsQuery.new.find(@dry.id))
        raise Error.new("The original trip is no longer in the Scheduler, so nothing can be copied to it", code: "source_gone") unless @record.source

        @source = Trip.kept.includes(Trip.shape(stops: %i[students photos])).find(@record.source.id)
        send(@action) # one of ACTIONS
      end
    end

    private

    def photo
      mine = @dry.photos.find(@id)
      raise Error.new("This photo is already used on the original trip. Pick another one", code: "already_used") if mine.used_at
      stop = source_stop!(mine.trip_stop_id)

      existing = stop.photos.to_a
      kept = existing.first(TripStop::MAX_PHOTOS - 1)
      photos = [ { position: 0, file: upload(mine) } ] + kept.each_with_index.map { |p, i| { id: p.id, position: i + 1 } } +
               (existing - kept).map { { id: it.id, _destroy: true } }
      save!(stops_attributes: [ { id: stop.line_id, photos_attributes: photos } ])
      mine.update!(used_at: Time.current)
    end

    def note
      result = @dry.stop_results.find_by(trip_stop_id: @id)
      raise Error, "This stop has no note to copy. Pick another stop" if result.nil? || result.note.blank?
      raise Error.new("This note is already copied to the original trip", code: "already_used") if result.note_used_at

      stop = source_stop!(result.trip_stop_id)
      text = [ stop.driver_note.to_s.strip.presence, result.note ].compact.join("\n")
      # For the driver only: a one-note stop is split, riders keep the note they had (V8-C1).
      save!(stops_attributes: [ { id: stop.line_id, driver_note: text, notes_split: true, rider_note: stop.rider_note } ])
      result.update!(note_used_at: Time.current)
    end

    def times
      raise Error.new("A shuttle's timetable is changed in the trip form. Open the trip and edit it there", code: "shuttle") if @source.corporate_shuttle?
      edited = @stop_times.present? || @end_time.present?
      raise Error, "No drive time yet: the driver has not driven the first and last stop" unless edited || @record.driven_minutes

      save!(attributes_for_times(edited))
      @dry.update!(times_used_at: Time.current)
    end

    def attributes_for_times(edited)
      return (@source.school_run? ? school_run_times : end_time_only) unless edited

      @source.school_run? ? edited_stop_times : edited_end_time
    end

    # School Run, edited: every point needs a time, each the same or later than the one before (plain HH:MM, no past midnight).
    def edited_stop_times
      msg = "Every stop needs a time, and each stop must be the same or later than the one before."
      given = Array(@stop_times).to_h { [ it[:stop_id].to_i, parse_time(it[:time], msg, "stop_times") ] }
      times = @record.stops.map { given[it.stop.line_id] || raise(Error.new(msg, code: "stop_times")) }
      raise Error.new(msg, code: "stop_times") if times.each_cons(2).any? { |a, b| b < a }

      rows = @record.stops.zip(times).filter_map { |row, time| (src = source_stop_of(row)) && { id: src.line_id, scheduled_time: time } }
      raise Error, "None of the stops is on the original trip any more. Change the original trip by hand" if rows.empty?

      { stops_attributes: rows, start_time: rows.first[:scheduled_time], end_time: rows.last[:scheduled_time] }
    end

    # Other kinds, edited: the end must be after the start; a trip with times at its stops moves its last stop too.
    def edited_end_time
      msg = "The end time must be after the start (#{TimeText.hm(@source.start_time)})."
      ends = parse_time(@end_time, msg, "end_time")
      raise Error.new(msg, code: "end_time") if ends <= @source.start_time

      last = @source.stops_in(1).reject(&:waypoint?).last
      { end_time: ends, **(last&.scheduled_time ? { stops_attributes: [ { id: last.line_id, scheduled_time: ends } ] } : {}) }
    end

    def parse_time(value, message, code)
      raise ArgumentError unless value.to_s.match?(/\A\d{1,2}:\d{2}\z/)

      Clock.minutes(value.to_s).tap { raise ArgumentError if it >= 1440 }
    rescue ArgumentError
      raise Error.new(message, code:)
    end

    # end = start + the minutes driven. A trip with times at its stops (Ad Hoc) takes its end from the last stop's time, so that
    # stop moves too (and the save refuses it if an earlier stop's time would then be later).
    def end_time_only
      ends = @source.start_time + @record.driven_minutes
      last = @source.stops_in(1).reject(&:waypoint?).last
      { end_time: ends, **(last&.scheduled_time ? { stops_attributes: [ { id: last.line_id, scheduled_time: ends } ] } : {}) }
    end

    # Every stop that has a driven time takes it, counted from the first pick-up (the first stop keeps its own time).
    def school_run_times
      driven = @record.stops.select { it.arrived_min && source_stop_of(it) }
      raise Error, "None of the stops is on the original trip any more. Change the original trip by hand" if driven.empty?

      first = driven.first
      base = source_stop_of(first).scheduled_time || @source.start_time
      stops = driven.to_h { [ source_stop_of(it).line_id, base + (it.arrived_min - first.arrived_min) ] }
      ends = @source.stops_in(1).reject(&:waypoint?).then { [ it.first, it.last ] }
      { stops_attributes: stops.map { |id, time| { id:, scheduled_time: time } },
        start_time: stops[ends.first.line_id], end_time: stops[ends.last.line_id] }.compact
    end

    def source_stop_of(row) = @record.source_stop_of(row.stop)&.then { |s| @source.stops.find { it.line_id == s.line_id } }

    def source_stop!(dry_stop_id)
      row = @record.stops.find { it.stop.line_id == dry_stop_id }
      source_stop_of(row) or raise Error.new("This stop is not on the original trip any more", code: "source_gone")
    end

    def save!(attributes)
      Trips::SaveFrom.call(trip: @source, attributes:, user: @user) # from today on (V9-R2)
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
