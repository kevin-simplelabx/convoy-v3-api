# The driver starts or ends a run in the Convoy Driver app (Ops Control, Live Map). The driver app endpoint calls this
# when it comes; the simulator uses it now. A run can be started early; it ends once. A start records early_min / late_min (minutes before / after Point 1's planned time).
module Occurrences
  class DriverProgress < ApplicationService
    ACTIONS = %w[start end].freeze

    # by: the driver's account (the status log), nil from the simulator.
    def initialize(occurrence, action, at: Time.current, by: nil)
      @occ = occurrence
      @action = action.to_s
      @at = at
      @by = by
    end

    def call
      raise Error.new("This step is not one the app knows. Update the app and try again", field: :action) unless ACTIONS.include?(@action)
      raise Error, "This run is #{@occ.status}, so it cannot be driven. Refresh your trips" if LiveMap::NOT_DRIVEN.include?(@occ.status)
      raise Error, "This run has already ended. Refresh your trips" if @occ.ended_at
      raise Error, "This run was missed, so it cannot be ended. Call the office" if @occ.missed? && @action == "end"

      if @action == "start"
        start!
      else
        @occ.update!(started_at: @occ.started_at || @at, ended_at: @at)
        Companies::Activate.call(@occ.company_id, at: @at)
      end
      @occ
    end

    private

    # Started in time on the phone, sent after the job marked it missed (offline): it is on the road after all.
    def start!
      return if @occ.started_at
      return @occ.update!(started_at: @at, **punctuality) unless @occ.missed?

      TripOccurrence.transaction do
        @occ.driver_start
        @occ.update!(started_at: @at, **punctuality)
        StatusLog.add(@occ, event: :driver_start, from: "missed", source: "driver", by: @by, at: @at)
      end
    end

    # How early or late the start was against Point 1's planned time, in whole minutes (disposals keep theirs on the disposal).
    def punctuality
      return {} if @occ.kind == "disposal"

      minutes = ((@occ.starts_at - @at) / 60).round
      { early_min: minutes.positive? ? minutes : nil, late_min: minutes.negative? ? -minutes : nil }
    end
  end
end
