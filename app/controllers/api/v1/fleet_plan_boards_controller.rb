# Plan > Live board for a day (V4-F2) and Best Bus for This Trip. Worked out on the server (FleetPlan::Board, Q1). `draft_id`
# (V4-F3) shows a draft over Live on the draft's date (`date` is ignored then). Any date from a year back to two years ahead:
# past the 120-day horizon Live comes from the generator.
module Api
  module V1
    class FleetPlanBoardsController < BaseController
      # GET /fleet_plan/board?date=&draft_id=&one_off=1&show_sb_operator=1
      def show
        authorize :fleet_plan_board, :show?
        render json: { data: FleetPlan::Board.call(date: draft ? nil : date, draft:, one_off: flag(:one_off), show_sb_operator: flag(:show_sb_operator)) }
      end

      # GET /fleet_plan/board/fit?date=&draft_id=&key=&show_sb_operator=1
      def fit
        authorize :fleet_plan_board, :fit?
        render json: { data: FleetPlan::BestBus.call(date: draft ? nil : date, draft:, key: params.require(:key), show_sb_operator: flag(:show_sb_operator)) }
      end

      private

      def draft = defined?(@draft) ? @draft : (@draft = params[:draft_id].presence && FleetPlanDraft.find(params[:draft_id]))

      def date
        day = params[:date].present? ? Date.iso8601(params[:date]) : Date.current
        raise ApplicationService::Error.new("Pick a date from a year back to two years ahead", field: :date) unless day.between?(Date.current - 1.year, Date.current + 2.years)

        day
      rescue Date::Error
        raise ApplicationService::Error.new("Pick a valid date (YYYY-MM-DD)", field: :date)
      end

      def flag(name) = ActiveModel::Type::Boolean.new.cast(params[name]) || false
    end
  end
end
