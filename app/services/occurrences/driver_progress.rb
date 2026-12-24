# The driver starts or ends a run in the Convoy Driver app (Ops Control, Live Map). The driver app endpoint calls this
# when it comes; the simulator uses it now. A run can be started early; it ends once. A start records early_min / late_min (minutes before / after Point 1's planned time).
module Occurrences
  class DriverProgress < ApplicationService
    ACTIONS = %w[start end].freeze

    def initialize(occurrence, action, at: Time.current)
      @occ = occurrence
      @action = action.to_s
      @at = at
    end

    def call
      raise Error, "Unknown action" unless ACTIONS.include?(@action)
      raise Error, "This run is #{@occ.status}" if LiveMap::NOT_DRIVEN.include?(@occ.status)
      raise Error, "This run has ended" if @occ.ended_at
      raise Error, "This run was missed" if @occ.missed? && @action == "end"

      if @action == "start"
        # Started in time on the phone, sent after the job marked it missed (offline): it is on the road after all.
        @occ.assign_attributes(status: "scheduled", missed_at: nil) if @occ.missed?
        @occ.update!(started_at: @at, **punctuality) unless @occ.started_at
      else
        @occ.update!(started_at: @occ.started_at || @at, ended_at: @at)
        Companies::Activate.call(@occ.company_id, at: @at)
      end
      @occ
    end

    private

    # How early or late the start was against Point 1's planned time, in whole minutes (disposals keep theirs on the disposal).
    def punctuality
      return {} if @occ.kind == "disposal"

      minutes = ((@occ.starts_at - @at) / 60).round
      { early_min: minutes.positive? ? minutes : nil, late_min: minutes.negative? ? -minutes : nil }
    end
  end
end
