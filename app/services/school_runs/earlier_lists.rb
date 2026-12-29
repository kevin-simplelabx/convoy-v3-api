# Earlier Lists of a School Run: the route lists its earlier revisions had (V9-R2), each until the day before the next list, and
# the ones kept before revisions (`route_list_versions`, no longer written). Oldest first.
# → [{ id, name, valid_until, stops, students }]
module SchoolRuns
  class EarlierLists < ApplicationService
    def initialize(trip)
      @trip = trip
    end

    def call
      old = @trip.route_list_versions.includes(stops: :students).map { |v| row(v.id, v.name, v.valid_until, v.stops) }
      dated = @trip.trip_revisions.select(&:normal?).sort_by(&:valid_from)
      # A change of a time or a note keeps the list: only a newly applied one ends the list before.
      lists = dated.slice_when { |a, b| [ a.route_list_name, a.route_list_imported_at ] != [ b.route_list_name, b.route_list_imported_at ] }.to_a
      old + lists.each_cons(2).filter_map do |list, nxt|
        last = list.last
        stops = last.stops.select { it.direction == 1 }
        row(last.id, last.route_list_name.presence || "Earlier list", nxt.first.valid_from - 1, stops) if stops.any? { it.students.any? }
      end
    end

    private

    def row(id, name, valid_until, stops) = { id:, name:, valid_until:, stops: stops.size, students: stops.sum { it.students.size } }
  end
end
