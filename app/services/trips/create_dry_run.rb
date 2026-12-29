# Create Dry Run (Scheduler trip drawer, V4-D1): a new one-off trip of kind dry_run on a date, copied from a Scheduler
# trip: its stops (name, address, pin, driver note, Street View, road pins to the next stop, times moved to the new start), no client,
# no price, no driver pay, no operator cost, nobody on board, its own Trip ID. It lasts as long as the trip (a shuttle:
# its first run). With Stop Photos = missing, photos are asked at the stops whose stop on the trip has none.
# Goes through Trips::Save, so it is audited, its run is synced and Undo is DELETE /trips/:id.
module Trips
  class CreateDryRun < ApplicationService
    COPIED = (%w[name use driver_note rider_note notes_split street_view_url path_after] + PlaceFields::WHERE).freeze

    # params: date (default tomorrow), start_time (default the trip's), vehicle_id (nil = Unassigned Trips), goal,
    # photo_mode, due_at, note.
    def initialize(source:, params:, user:)
      @source = source
      @params = params.to_h.symbolize_keys
      @user = user
    end

    def call
      raise Error, "This trip is already a dry run. Make the dry run from the original trip" if @source.dry_run?

      @source = @source.on([ date, @source.starts_on ].max) # the route of the dry run's date (V9-R2)
      Save.call(trip: Trip.new, attributes:, user: @user).trip
    end

    private

    def attributes
      start = start_time
      {
        kind: "dry_run", title: "Dry Run: #{@source.title}".truncate(255), starts_on: date, days: [],
        start_time: start, end_time: start + duration, vehicles_count: 1,
        vehicle_requirements_attributes: [ { vehicle_type_id: vehicle_type_id, count: 1 } ],
        vehicle_slots_attributes: vehicle ? [ { slot_no: 1, vehicle_id: vehicle.id } ] : [],
        stops_attributes: stops(start - @source.start_time),
        dry_run_attributes: { source_trip_id: @source.id, goal: @params[:goal].presence || "learn",
                              photo_mode: @params[:photo_mode].presence || "missing", due_at: @params[:due_at].presence,
                              note: @params[:note] }
      }
    end

    def date
      value = @params[:date].present? ? Date.parse(@params[:date].to_s) : Date.current + 1
      raise Error.new("#{Company.date_text(value)} has passed. Pick today or a later date", field: :date) if value < Date.current

      value
    rescue Date::Error
      raise Error.new("Pick the date of the dry run", field_code: "required", field: :date)
    end

    def start_time
      value = @params[:start_time].present? ? Clock.minutes(@params[:start_time]) : @source.start_time
      raise Error.new("Pick a start time on the same day, from #{TimeText.range(0, 1439)}", field: :start_time) unless (0...1440).cover?(value)

      value
    rescue ArgumentError
      raise Error.new("Pick the start time of the dry run, like 07:30", field: :start_time)
    end

    # As long as the trip: a shuttle's start and end are its first run's.
    def duration = [ @source.end_time - @source.start_time, 1 ].max

    def vehicle
      return @vehicle if defined?(@vehicle)

      @vehicle = @params[:vehicle_id].presence && Vehicle.kept.find(@params[:vehicle_id])
    end

    def vehicle_type_id
      @source.vehicle_requirements.min_by(&:id)&.vehicle_type_id ||
        VehicleTypes::ForVehicle.type_of(vehicle, VehicleTypes::ForVehicle.types)&.id
    end

    # The way-there stops (a shuttle: those of its first run, with that run's times), positions and road pins kept. Times move with the start; a time past midnight wraps.
    def stops(offset)
      first_run = @source.corporate_shuttle? ? @source.runs.select { it.direction == 1 }.min_by(&:position) : nil
      list = @source.stops_in(1)
      times = first_run ? first_run.stop_minutes : list.map(&:scheduled_time)
      list.each_with_index.map do |s, i|
        s.slice(*COPIED).merge(direction: 1, position: s.position, source_stop_id: s.line_id,
                               scheduled_time: times[i] && ((times[i] + offset) % 1440))
      end
    end
  end
end
