# The Scheduler grid for a date range (Day or Week): the vehicles (with the Scheduler's filters and sort), every run in
# the range (runs exist up to meta.horizon; later dates are empty), the unassigned runs, and the nearest dates with unassigned runs
# before and after the range.
module Api
  module V1
    class SchedulerController < BaseController
      MAX_DAYS = 42

      def show
        authorize :scheduler
        from = Date.parse(params.require(:from))
        to = params[:to].present? ? Date.parse(params[:to]) : from
        return render_error(:bad_request, "Pick up to #{MAX_DAYS} days, with the start on or before the end") if (to - from).to_i >= MAX_DAYS || to < from

        search = VehicleSearch.new(policy_scope(Vehicle).kept, params)
        runs = OccurrenceWindow.new(from:, to:).all
        visits = policy_scope(MaintenanceVisit).on_grid.between(from, to).includes(:vehicle, :driver, :workshop, :lines, :invoices)
        time_offs = policy_scope(DriverTimeOff).overlapping(from, to).includes(:driver, :operator_driver, :created_by).order(:starts_on, :id).to_a
        placement = DriverTimeOffBlocks.new(time_offs, from:, to:, runs:)
        render json: {
          data: {
            vehicles: VehicleBlueprint.render_as_hash(search.call.decorate, vehicle_types: VehicleTypes::ForVehicle.types),
            occurrences: TripOccurrenceBlueprint.render_as_hash(runs.select(&:vehicle_id).map(&:decorate), time_offs: placement.unkept_by_run),
            unassigned: TripOccurrenceBlueprint.render_as_hash(runs.reject(&:vehicle_id).map(&:decorate)),
            # Workshop visits as purple blocks on the bus (not draggable; click opens the maintenance dialog)
            maintenance: MaintenanceVisitBlueprint.render_as_hash(visits.decorate),
            # Driver Time Off (V5-B1): striped amber blocks on every bus the driver drives that day; ring when to_decide > 0
            time_offs: DriverTimeOffBlueprint.render_as_hash(time_offs, placement:)
          },
          meta: { from:, to:, horizon: Occurrences::Sync.horizon, facets: search.facets, **unassigned_nav(from, to) }
        }
      end

      # GET /scheduler/trip_search?q=&date= (&to= in Week view) — trips found by text: the days shown first, then other days, with
      # what the grid needs to filter itself to the buses serving them (SchedulerTripSearch).
      def trip_search
        authorize :scheduler
        from = summary_date
        to = params[:to].present? ? iso_date(params[:to]) : from
        search = SchedulerTripSearch.new(policy_scope(TripOccurrence), policy_scope(Vehicle).kept, q: params[:q], from:, to:)
        found = search.call
        render json: {
          data: {
            day: TripSearchRowBlueprint.render_as_hash(found.day.map(&:decorate)),
            other: TripSearchRowBlueprint.render_as_hash(found.other.map(&:decorate)),
            occurrence_ids: found.occurrence_ids, unassigned_ids: found.unassigned_ids, vehicle_ids: found.vehicle_ids
          },
          meta: { q: search.q, from:, to:, day_total: found.day_total, other_total: found.other_total, horizon: Occurrences::Sync.horizon }
        }
      end

      # GET /scheduler/assign_summary?date= — Assign Shuttle Runs: every shuttle not ended by that day (default today)
      # with how many run slots are assigned on it (on its first day when it starts later).
      def assign_summary
        authorize :scheduler, :show?
        date = summary_date
        trips = Trip.kept.corporate_shuttle.where("trips.end_mode = 'never' OR trips.ends_on >= ? OR trips.starts_on >= ?", date, date)
                    .includes(:client, Trip.shape(:vehicle_slots, { runs: :slots }), assignments: :slots).order(:title)
        rows = trips.map do |t|
          slots = Assignments::Board.call(t, date)
          done = slots.count { |s| s.vehicle_id || s.operator_id }
          { trip_id: t.id, title: t.title, client_name: t.client.name, runs: t.runs.size, vehicles: t.vehicles_count,
            assigned: done, total: slots.size, status: done == slots.size ? "all" : (done.zero? ? "none" : "some") }
        end
        render json: { data: rows, meta: { open: rows.count { |r| r[:status] != "all" } } }
      end

      private

      def summary_date
        params[:date].present? ? iso_date(params[:date]) : Date.current
      end

      def iso_date(value)
        Date.iso8601(value.to_s)
      rescue Date::Error
        raise ApplicationService::Error.new("Enter the date like 2026-11-02", field: :date)
      end

      # Previous and next dates that have unassigned runs (stored rows).
      def unassigned_nav(from, to)
        scope = TripOccurrence.unassigned.where("starts_at > ?", Time.current)
        { unassigned_before: scope.where(date: ...from).maximum(:date), unassigned_after: scope.where("date > ?", to).minimum(:date) }
      end
    end
  end
end
