# Fleet > Drivers > View Details > Shift Log (V5-A1): when the driver went On Shift and Off Shift in the Driver app. The
# shift belongs to the person; this company sees only what falls in its membership (joined … left), and the run that
# switched a shift on only when it is this company's.
module Api
  module V1
    class DriverShiftsController < BaseController
      DAYS = 14
      LOOK_BACK = 120.days

      # GET /drivers/:driver_id/shifts → { now { on, since } | null, days [{ date, periods [{ from, to | null, continues,
      # continued, started_by, ended_by, trip { id, date, trip_label } | null }], total_minutes }] } — the last 14 days that
      # have periods, newest first. now = null when the driver has no Driver app account; since = null when before joining.
      def index
        driver = authorize Driver.kept.find(params[:driver_id]), :show?
        account = driver.driver_account
        joined = driver.joined_at || (driver.created_at if driver.active?) # an active driver added before joined_at was kept
        return render(json: { data: { now: nil, days: [] } }) if account.nil? || joined.nil?

        window = joined...(driver.left_at || Time.current + 1.day)
        periods = account.shifts.logged.where(started_at: ...window.end).where("ended_at IS NULL OR ended_at > ?", [ window.begin, LOOK_BACK.ago ].max)
                         .order(started_at: :desc).to_a
        render json: { data: { now: now(account, window), days: days(periods, window) } }
      end

      private

      def now(account, window)
        state = ::DriverApp::Shift.state(account)
        state[:since] && !window.cover?(state[:since]) ? state.merge(since: nil) : state
      end

      def days(periods, window)
        trips = trips_of(periods)
        ::Shifts::Days.new(periods, window:).call do |piece, period|
          { trip: piece[:started_by] ? trips[[ period.start_occurrence_id, period.start_occurrence_date ]] : nil }
        end.first(DAYS)
      end

      # The runs that switched a shift on, when they are this company's (the tenant scope leaves the others out).
      def trips_of(periods)
        ids = periods.filter_map { it.start_occurrence_id if it.start_company_id == current_company.id }
        return {} if ids.empty?

        TripOccurrence.where(id: ids).to_a.to_h { [ [ it.id, it.date ], { id: it.id, date: it.date, trip_label: it.trip_label } ] }
      end
    end
  end
end
