# User calendars (school or general) with their days. New school calendars start from the MOE School Calendar,
# blank, or a copy of another calendar. V8-C4: the built-in MOE School Calendar (company_id NULL) is listed first for
# every company, can be picked and copied, never changed or deleted here (403 calendar_built_in).
module Api
  module V1
    class CalendarsController < BaseController
      # Tabs of Settings > Calendars, with how many trips use each calendar.
      def index
        authorize Calendar
        calendars = policy_scope(Calendar).kept.includes(:term_days).order(built_in: :desc, name: :asc)
        trips = Trip.kept.recurring.where(calendar_id: calendars.select(:id)).group(:calendar_id).count
        # V7-G2: + School Runs whose schools follow it (2+ schools; such a trip has no calendar of its own)
        TripParty.joins(:trip).merge(Trip.kept.recurring).where(calendar_id: calendars.select(:id)).group(:calendar_id)
                 .distinct.count(:trip_id).each { |id, n| trips[id] = trips[id].to_i + n }
        render_list calendars, CalendarBlueprint, trips_count: trips
      end

      # GET /calendars/:id?year=2026 — the days touching that year (every day without year).
      def show
        calendar = authorize(find_calendar)
        render_data calendar, CalendarBlueprint, view: :with_days, year: params[:year].presence&.to_i
      end

      # GET /calendars/:id/trips?year=2026 — Trips Using This Calendar, with the runs skipped that year.
      def trips
        calendar = authorize(find_calendar, :show?)
        year = (params[:year].presence || Date.current.year).to_i
        render_list Calendars::TripsUsing.call(calendar:, year:, company: current_company), CalendarTripBlueprint, meta: { year: }
      end

      # POST /calendars { calendar: {name, kind, observed_holidays}, start_from: moe | blank | <calendar id> }
      def create
        calendar = authorize Calendar.new(calendar_params)
        Calendar.transaction do
          calendar.save!
          start_from(calendar)
        end
        render_data calendar.reload, CalendarBlueprint, view: :with_days, status: :created
      end

      def update
        calendar = authorize refuse_built_in(find_calendar)
        calendar.update!(calendar_params)
        render_data calendar, CalendarBlueprint, view: :with_days
      end

      def destroy
        calendar = refuse_built_in(find_calendar)
        authorize calendar, :update?
        return render_error(:unprocessable_content, "This calendar is used by trips, so it can't be deleted") if calendar.in_use?

        calendar.discard!
        head :no_content
      end

      private

      def find_calendar = policy_scope(Calendar).kept.includes(:days, :term_days).find(params[:id])

      # The built-in MOE School Calendar is the same for every company: 403 with a clear message (Make a Copy instead).
      def refuse_built_in(calendar)
        return calendar unless calendar.built_in?

        skip_authorization
        raise ApplicationService::Forbidden.new(Calendar.built_in_message, code: "calendar_built_in")
      end

      def calendar_params = params.expect(calendar: %i[name kind observed_holidays morning_time afternoon_time])

      def start_from(calendar)
        case params[:start_from]
        when "moe" then calendar.apply_moe_preset! if calendar.school?
        when /\A\d+\z/
          source = policy_scope(Calendar).kept.find(params[:start_from])
          return calendar.apply_moe_preset! if source.built_in? && calendar.school?

          source.days.reject(&:term?).each { |d| calendar.days.create!(d.attributes.except("id", "calendar_id", "company_id", "created_at", "updated_at")) }
        end
      end
    end
  end
end
