# Runs a one-off trip still has on a date it no longer runs on: before V9-R2, moving the trip to a later date left them behind,
# so the trip could be driven, billed and paid twice. What `rake trips:left_behind_runs` lists, for the current company; reads
# only. Not every one is wrong: a run that was driven before the office moved the trip is on the old date too.
module Trips
  class LeftBehindRuns < ApplicationService
    Row = Data.define(:trip_id, :trip_label, :trip_date, :occurrence_id, :date, :status, :started, :invoiced, :in_driver_pay) do
      def to_s
        marks = [ status, ("started by the driver" if started), ("on a client invoice" if invoiced), ("in a driver's pay" if in_driver_pay) ]
        "trip #{trip_id} (#{trip_label}), now on #{trip_date}: run #{occurrence_id} on #{date}, #{marks.compact.join(', ')}"
      end
    end

    def call
      runs = TripOccurrence.visible.joins(:trip).merge(Trip.one_off).where("trip_occurrences.date <> trips.starts_on")
                           .order("trip_occurrences.trip_id", "trip_occurrences.date", "trip_occurrences.slot_no")
                           .pluck("trip_occurrences.trip_id", "trip_occurrences.trip_label", "trips.starts_on", "trip_occurrences.id", "trip_occurrences.date",
                                  "trip_occurrences.status", "trip_occurrences.started_at")
      return [] if runs.empty?

      keys = runs.map { |run| run.values_at(3, 4) }
      invoiced = pointing(ClientInvoiceLineRun.where(active: true), keys)
      paid = pointing(DriverPayMonthRun, keys)
      runs.map { |*run, started_at| Row.new(*run, started_at.present?, invoiced.include?(run[3]), paid.include?(run[3])) }
    end

    private

    def pointing(scope, keys) = scope.where([ :occurrence_id, :occurrence_date ] => keys).distinct.pluck(:occurrence_id).to_set
  end
end
