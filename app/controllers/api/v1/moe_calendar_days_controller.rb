# Convoy Admin > MOE School Calendar (V8-C4): the days of the built-in calendar every company reads: School Terms
# (kind term), holidays (hol), No School (ns), Early Dismissal / Late Arrival. A new year = its four terms + its
# holidays. A change re-syncs the runs of every company whose trips (or schools) follow the calendar, one job each.
#   GET    /admin/calendars/moe/days?year=2028   the calendar with its terms and days (same shape as GET /calendars/:id)
#   POST   /admin/calendars/moe/days             { calendar_day: {kind, starts_on, ends_on, label, usual_time, new_time} }
#   PATCH  /admin/calendars/moe/days/:id
#   DELETE /admin/calendars/moe/days/:id
module Api
  module V1
    class MoeCalendarDaysController < BaseController
      skip_before_action :assign_tenant
      # Platform data (no company): read and written outside any tenant.
      around_action { |_, action| ActsAsTenant.without_tenant(&action) }
      before_action :set_calendar

      def index
        authorize :platform, :index?
        render_data @calendar, CalendarBlueprint, view: :with_days, year: params[:year].presence&.to_i
      end

      def create
        authorize :platform, :create?
        day = @calendar.days.create!(day_params)
        render_data day, CalendarDayBlueprint, status: :created
      end

      def update
        authorize :platform, :update?
        day = @calendar.days.find(params[:id])
        day.update!(day_params)
        render_data day, CalendarDayBlueprint
      end

      def destroy
        authorize :platform, :destroy?
        @calendar.days.find(params[:id]).destroy!
        head :no_content
      end

      private

      def set_calendar
        @calendar = Calendar.moe or raise ActiveRecord::RecordNotFound, "The MOE School Calendar is not set up"
      end

      def day_params = params.expect(calendar_day: %i[kind starts_on ends_on label usual_time new_time])
    end
  end
end
