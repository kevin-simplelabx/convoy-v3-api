# Career Metrics (Account): completed runs, hours driven and distance, for each company record of the driver; the app
# shows This Company (the picked one) and All Time (every company). A record counts its runs from the day the driver
# joined (to the day they left, for a past one). Hours = started → ended in the app, else the planned times; distance =
# the GPS trip summary, so runs without GPS add none. Returns { "driver-4" => { trips:, hours:, km: } }.
module DriverApp
  class Metrics < ApplicationService
    ZERO = { trips: 0, hours: 0.0, km: 0.0 }.freeze
    COLUMNS = { Driver => :driver_id, OperatorDriver => :operator_driver_id }.freeze

    def initialize(members:)
      @members = members
    end

    def call
      return {} if @members.empty?

      rows = ActsAsTenant.without_tenant do
        scope = TripOccurrence.where(status: "completed")
        scope = @members.map { |m| scope.where(COLUMNS.fetch(m.class) => m.id, date: m.joined_at&.to_date..m.left_at&.to_date) }.reduce(:or)
        scope.left_joins(:trip_summary).group(:driver_id, :operator_driver_id).pluck(
          :driver_id, :operator_driver_id, Arel.sql("COUNT(*)"),
          Arel.sql("SUM(EXTRACT(EPOCH FROM COALESCE(CASE WHEN trip_occurrences.completed_via IS DISTINCT FROM 'office' THEN trip_occurrences.ended_at END, trip_occurrences.ends_at) - COALESCE(trip_occurrences.started_at, trip_occurrences.starts_at)))"),
          Arel.sql("SUM(occurrence_trip_summaries.distance_km)")
        )
      end
      rows.to_h do |driver_id, operator_driver_id, trips, seconds, km|
        key = driver_id ? "driver-#{driver_id}" : "operator_driver-#{operator_driver_id}"
        [ key, { trips:, hours: (seconds.to_f / 3600).round(1), km: km.to_f.round(1) } ]
      end
    end

    # { this_company:, all_time: } for the Account screen.
    def self.summary(members:, current_key:)
      per = call(members:)
      all = per.values.reduce(ZERO.dup) { |sum, m| sum.merge(m) { |_k, a, b| a + b } }
      { this_company: per[current_key] || ZERO, all_time: all.merge(hours: all[:hours].round(1), km: all[:km].round(1)) }
    end
  end
end
