# Where a run is for the Client Portal (logic/app-feed.js liveState): scheduled, on_the_way, started, ended, missed. Only
# the driver moves it (V8-A2, no clock guesses): On the Way once the driver starts, Started once they leave the first stop,
# Ended when they (or the office) end it; Scheduled until then, also past the start time. Cancelled = ended. Missed: the
# driver never started it (TripOccurrence#missed_run?).
module Portal
  module RunState
    LABELS = { "scheduled" => "Scheduled", "on_the_way" => "On the way", "started" => "Started", "ended" => "Ended", "missed" => "Missed" }.freeze

    # RunStatus#portal.
    def self.call(occ, now = Time.current) = occ.run_status(now).portal

    def self.on_road?(state) = %w[on_the_way started].include?(state)

    # Nothing more to wait for.
    def self.over?(state) = %w[ended missed].include?(state)
  end
end
