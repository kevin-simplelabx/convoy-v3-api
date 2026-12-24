# Driver Time Off (V5-B1): the Scheduler's dialog (empty-slot menu or a block on a bus). Runs are never moved; the office
# marks Keep per overlapping run (saved at once). Any company user; the Editing switch is not needed.
module Api
  module V1
    class DriverTimeOffsController < BaseController
      FIELDS = %i[driver_id kind starts_on ends_on start_time end_time note].freeze
      INCLUDES = [ :driver, :operator_driver, :created_by ].freeze

      # GET /driver_time_offs?driver_id=&from=&to= — newest start first; with from + to (up to 42 days) every row has its
      # blocks / overlaps / to_decide in those dates.
      def index
        authorize DriverTimeOff
        scope = policy_scope(DriverTimeOff).includes(*INCLUDES).order(starts_on: :desc, id: :desc)
        scope = scope.where(driver_id: params[:driver_id]) if params[:driver_id].present?
        return render_page(scope, DriverTimeOffBlueprint) unless params[:from].present? && params[:to].present?

        from = date_param(:from)
        to = date_param(:to)
        return render_error(:bad_request, "Pick up to #{SchedulerController::MAX_DAYS} days") if to < from || (to - from).to_i >= SchedulerController::MAX_DAYS

        scope = scope.overlapping(from, to)
        render_page scope, DriverTimeOffBlueprint, placement: DriverTimeOffBlocks.new(scope.to_a, from:, to:)
      end

      # GET /driver_time_offs/:id — with files and its blocks over its whole date range.
      def show
        render_full authorize(find)
      end

      # POST (multipart or JSON) { driver_time_off: {...}, files: [], remove_file_ids: [] }
      def create
        save(authorize(DriverTimeOff.new), :created)
      end

      def update
        save(authorize(find), :ok)
      end

      # DELETE — hard delete with its files and keeps.
      def destroy
        authorize(find).destroy!
        head :no_content
      end

      # PUT /driver_time_offs/:id/keeps/:occurrence_id?date= — Keep: the run stays (the driver can still make it).
      # 422 not_overlapping when the run is not on one of the time off's buses at that time.
      def keep
        time_off = authorize(find)
        date = date_param(:date)
        occurrence_id = params[:occurrence_id].to_i
        unless DriverTimeOffBlocks.new([ time_off ], from: date, to: date).overlaps?(time_off, occurrence_id, date)
          raise ApplicationService::Error.new("This run is not in the time off, so there is nothing to keep. Reload the Scheduler", code: "not_overlapping")
        end

        time_off.keeps.create_or_find_by!(occurrence_id:, occurrence_date: date) { it.assign_attributes(company_id: time_off.company_id, kept_by: current_user) }
        render_full time_off
      end

      # DELETE /driver_time_offs/:id/keeps/:occurrence_id?date= — back to "to decide".
      def unkeep
        time_off = authorize(find, :keep?)
        time_off.keeps.where(occurrence_id: params[:occurrence_id], occurrence_date: date_param(:date)).find_each(&:destroy!)
        render_full time_off
      end

      private

      def date_param(name)
        Date.parse(params.require(name).to_s)
      rescue ArgumentError
        raise ApplicationService::Error.new("#{params[name]} is not a date. Send it as YYYY-MM-DD, like 2026-12-24", field: name)
      end

      def find = policy_scope(DriverTimeOff).includes(*INCLUDES).find(params[:id])

      def render_full(time_off, status: :ok)
        placement = DriverTimeOffBlocks.new([ time_off ], from: time_off.starts_on, to: time_off.ends_on)
        render_data time_off, DriverTimeOffBlueprint, view: :full, placement:, status:
      end

      def save(time_off, status)
        saved = DriverTimeOffs::Save.call(time_off:, attributes: params.require(:driver_time_off).permit(*FIELDS), user: current_user,
                                          files: params[:files], remove_file_ids: params[:remove_file_ids])
        render_full saved, status:
      end
    end
  end
end
