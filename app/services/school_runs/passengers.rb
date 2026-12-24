# Passenger List of a run (trip drawer, Live Map, Driver app): every stop with its students, as the route list in force
# that day had them (an Earlier List for dates before an Apply From), and each student's state on the run
# (occurrence_passengers): expected, not_boarding, boarded, not_boarded, alighted.
module SchoolRuns
  class Passengers < ApplicationService
    # Does the route list in force that day have any student? (a School Run without one is only counted)
    def self.named?(occurrence)
      trip = occurrence.trip
      version = trip.route_list_versions.where(valid_until: occurrence.date..).order(:valid_until).first
      stops = version ? version.stops : trip.stops.where(direction: 1)
      stops.joins(:students).exists?
    end

    def initialize(occurrence)
      @occ = occurrence
      @trip = occurrence.trip
    end

    def call
      marks = @occ.passenger_marks.index_by(&:passenger_key)
      version = @trip.route_list_versions.where(valid_until: @occ.date..).order(:valid_until).first
      stops = version ? version.stops.includes(:students) : TripStop.where(trip_id: @trip.id, direction: 1).includes(:students).order(:position)
      {
        list: version ? version.name : (@trip.route_list_name || "Current list"),
        stops: stops.map do |s|
          { name: s.name, time: Clock.hm(s.scheduled_time), students: s.students.map { |st| student(st, marks[st.key]) } }
        end
      }
    end

    private

    def student(st, mark)
      { key: st.key, name: st.name, class_name: st.class_name, parent_name: st.parent_name, phone: PhoneNormalizer.display(st.phone), phone2: PhoneNormalizer.display(st.phone2), phone2_name: st.phone2_name,
        note: st.note, status: mark&.state || "expected", boarded_at: mark&.boarded_at, alighted_at: mark&.alighted_at,
        by: mark&.marked_by, at: mark&.updated_at }
    end
  end
end
