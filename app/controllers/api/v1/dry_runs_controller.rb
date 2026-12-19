# Dry Runs page (V4-D3). :id is the dry run's own id (`id` of a row). Tabs: all | upcoming | due_soon | done | overdue; q looks at the
# trip, the original trip, Trip ID, bus and driver. The use actions change the original trip through the normal trip save.
module Api
  module V1
    class DryRunsController < BaseController
      # GET /dry_runs?tab=&q=&page=
      def index
        authorize :dry_run
        query = DryRunsQuery.new(tab: params[:tab], q: params[:q])
        pagy, rows = pagy(query.rows)
        render json: { data: rows.map { DryRuns::Presenter.row(it) },
                       meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages, tab: params[:tab].presence_in(DryRunsQuery::TABS) || "all",
                               counts: DryRunsQuery.new.counts } }
      end

      def show
        authorize :dry_run, :show?
        render json: { data: detail }
      end

      # GET /dry_runs/:id/export.csv
      def export
        authorize :dry_run
        file = DryRuns::Export.new(record)
        send_data file.csv, filename: file.filename("csv"), type: "text/csv"
      end

      # GET /dry_runs/:id/photos.zip
      def photos
        authorize :dry_run, :export?
        file = DryRuns::Export.new(record)
        zip = file.zip or raise ApplicationService::Error.new("The driver has sent no photos yet", code: "no_photos")
        send_file zip.path, filename: file.filename("zip"), type: "application/zip" # the temp file goes with the Tempfile object
      end

      # POST /dry_runs/:id/photos/:photo_id/use
      def use_photo = apply_use("photo", params[:photo_id])
      # POST /dry_runs/:id/stops/:stop_id/use_note
      def use_note = apply_use("note", params[:stop_id])
      # POST /dry_runs/:id/use_times
      # optional body: stop_times [{ stop_id, time }] (School Run) or end_time "HH:MM" (other kinds); none = the driven times
      def use_times = apply_use("times", nil, stop_times: params[:stop_times]&.map { it.permit(:stop_id, :time) }, end_time: params[:end_time])

      private

      def dry = DryRunsQuery.new.find(params[:id])
      def record = DryRuns::Record.new(dry)
      def detail = DryRuns::Presenter.detail(dry)

      def apply_use(action, id = nil, **times)
        authorize :dry_run, :use?
        DryRuns::Use.call(dry: TripDryRun.find(params[:id]), user: current_user, action:, id:, **times)
        render json: { data: detail }
      end
    end
  end
end
