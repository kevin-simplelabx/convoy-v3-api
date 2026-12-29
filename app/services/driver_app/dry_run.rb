# A dry run in the Convoy Driver app (V4-D2): the briefing, a photo and a note / missed-photo reason per stop, and Send to
# the Office. The phone keeps retrying until the server answers 2xx, so every call can be sent again:
#   briefed  Got It, Start the Dry Run (set once)
#   photo    the stop's photo (multipart: stop_id, taken_at, photo); a retake replaces it, an older one sent late is ignored;
#            a photo clears the stop's missed-photo reason
#   stop     { note } (empty clears it) or { miss: nosafe | blocked | other } (ignored once the stop has a photo)
#   done     the normal complete + done_at; complete: false until the photos and notes the phone counted have arrived
# These work after the run ended too: what arrives after done is merged and sets results_updated_at. Only the run's own driver.
module DriverApp
  class DryRun < ApplicationService
    ACTIONS = %w[briefed photo stop done].freeze

    def initialize(account:, member:, occ:, action:, params:)
      @account = account
      @member = member
      @occ = occ
      @action = action.to_s
      @params = params.to_h.deep_symbolize_keys
    end

    def call
      raise Error.new("The app asked for something a dry run cannot do. Update the app and try again", field_code: "not_in_list", field: :action) unless ACTIONS.include?(@action)

      @dry = @occ.trip&.dry_run or raise Error.new("This trip is not a dry run", code: "not_dry_run")
      raise Error.new("This trip was given to another driver", code: "replaced") unless Runs.mine?(@occ, @member)
      raise Error.new("This trip was cancelled", code: "cancelled") if @occ.cancelled?

      TripDryRun.transaction do
        @dry.lock!
        public_send(@action)
      end
    end

    # The Run's results as the phone resumes from: the stops asked, and per stop the photo, note and missed-photo reason.
    def self.info(occ)
      d = occ.trip&.dry_run or return nil
      { goal: d.goal, goal_name: d.goal_name, asked_stop_ids: occ.trip.stops.select(&:photo_asked).map(&:line_id), due_at: d.due_at, note: d.note,
        briefed_at: d.briefed_at, done_at: d.done_at, results_updated_at: d.results_updated_at }
    end

    def self.results(occ)
      d = occ.trip&.dry_run or return []
      photos = d.photos.index_by(&:trip_stop_id)
      notes = d.stop_results.index_by(&:trip_stop_id)
      occ.trip.stops.reject(&:waypoint?).map do |s|
        { stop_id: s.line_id, position: s.position, name: s.name, asked: s.photo_asked,
          photo: photos[s.line_id] && photos[s.line_id].decorate.file_info(:photo, versions: [ :thumb ]).merge(taken_at: photos[s.line_id].taken_at),
          note: notes[s.line_id]&.note, miss: notes[s.line_id]&.miss_reason }
      end
    end

    def briefed
      @dry.update!(briefed_at: @dry.briefed_at || time(:at), driver_id: driver_id || @dry.driver_id)
      answer
    end

    def photo
      stop = stop!
      file = @params[:photo]
      raise Error.new("Take the photo again. The app did not send it", field_code: "required", field: :photo, details: { photo: [ "can't be blank" ] }) unless file.respond_to?(:original_filename)

      taken = time(:taken_at)
      row = @dry.photos.find_or_initialize_by(trip_stop_id: stop.line_id)
      return answer if row.persisted? && row.taken_at >= taken # an older upload sent again after a retake

      row.company_id = @occ.company_id
      row.update!(photo: file, taken_at: taken, used_at: nil)
      missed = @dry.stop_results.find_by(trip_stop_id: stop.line_id)
      tidy(missed) if missed&.update!(miss_reason: nil)
      updated!
      answer
    rescue ActiveRecord::RecordInvalid => e
      raise Error.for(e.record)
    end

    def stop
      stop = stop!
      raise Error.new("Write a note, or say why there is no photo", field_code: "required", field: :note, details: { note: [ "or miss is needed" ] }) unless @params.key?(:note) || @params.key?(:miss)

      row = @dry.stop_results.find_or_initialize_by(trip_stop_id: stop.line_id)
      row.company_id = @occ.company_id
      row.assign_attributes(note: @params[:note]) if @params.key?(:note)
      row.note_used_at = nil if row.note_changed?
      raise Error.new("Pick why there is no photo from the list", field_code: "not_in_list", field: :miss, details: { miss: [ "is not on the list" ] }) if @params[:miss].present? && DryRunStop::MISS_REASONS.exclude?(@params[:miss])

      row.miss_reason = @params[:miss].presence if @params.key?(:miss) && !@dry.photos.exists?(trip_stop_id: stop.line_id)

      changed = row.changed?
      row.save!
      tidy(row)
      updated! if changed
      answer
    rescue ActiveRecord::RecordInvalid => e
      raise Error.for(e.record)
    end

    def done
      @dry.update!(done_at: @dry.done_at || time(:done_at), driver_id: driver_id || @dry.driver_id)
      Drive.call(account: @account, member: @member, occ: @occ, action: "complete", params: @params.slice(:client_id, :at, :feedback)) unless @occ.ended_at
      answer
    end

    private

    # { complete, … }: the phone counts what it queued; complete once that many have arrived.
    def answer
      photos = @dry.photos.count
      notes = @dry.stop_results.where.not(note: nil).count
      expected = { photos: @params[:photos_expected].to_i, notes: @params[:notes_expected].to_i }
      { briefed_at: @dry.briefed_at, done_at: @dry.done_at, results_updated_at: @dry.results_updated_at,
        photos: { expected: expected[:photos], received: photos }, notes: { expected: expected[:notes], received: notes },
        complete: @dry.done_at.present? && photos >= expected[:photos] && notes >= expected[:notes] }
    end

    def stop!
      stop = @occ.trip.stops.find { it.line_id == @params[:stop_id].to_i }
      raise Error.new("This stop is not on the dry run. Reload the trip and try again", field_code: "not_in_list", field: :stop_id, details: { stop_id: [ "is not a stop of this trip" ] }) unless stop
      raise Error.new("A waypoint has no photo or note. Pick a stop", code: "waypoint", field: :stop_id, details: { stop_id: [ "is a waypoint" ] }) if stop.waypoint?

      stop
    end

    # A row with nothing left to say goes.
    def tidy(row) = (row.note.nil? && row.miss_reason.nil? ? row.destroy : row)

    # After Send to the Office the office has the result: later items are merged and the office sees it changed.
    def updated! = (@dry.update!(results_updated_at: Time.current) if @dry.done_at)

    def driver_id = @member.is_a?(Driver) ? @member.id : nil

    def time(key)
      given = @params[key].presence && Time.zone.iso8601(@params[key].to_s)
      [ given || Time.current, Time.current ].min
    rescue ArgumentError
      raise Error.new("The time the app sent is not valid. Update the app and try again", code: "invalid", field: key, details: { key => [ "is not a time" ] })
    end
  end
end
