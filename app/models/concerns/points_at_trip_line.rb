# A record outside the trip that points at one of its timings or stops: it keeps the line's id, which no edit of the trip
# changes (`trip_run_id`, `trip_stop_id`), and shows the row of the revision in force today.
#   points_at_trip_run optional: true   # trip_run, trip_run=; preload :run_line with PointsAtTripLine::RUN
#   points_at_trip_stop                 # trip_stop, trip_stop=; preload with PointsAtTripLine::STOP
module PointsAtTripLine
  extend ActiveSupport::Concern

  RUN = { run_line: { rows: :trip_revision } }.freeze
  STOP = { stop_line: { rows: :trip_revision } }.freeze

  class_methods do
    def points_at_trip_run(**) = points_at_line(:run_line, "TripRunLine", :trip_run_id, :trip_run, **)

    def points_at_trip_stop(as: :trip_stop, **) = points_at_line(:stop_line, "TripStopLine", :trip_stop_id, as, **)

    private

    def points_at_line(association, class_name, column, reader, **options)
      belongs_to(association, class_name:, foreign_key: column, inverse_of: false, **options)
      define_method(reader) { public_send(association)&.row_on }
      define_method(:"#{reader}=") { |row| public_send(:"#{association}=", row&.line) }
    end
  end
end
