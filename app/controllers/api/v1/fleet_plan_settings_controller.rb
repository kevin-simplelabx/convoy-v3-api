# Plan > Goals and Costs (V4-F1, code name FleetPlan; no `FleetPlan` controller namespace because the service module has that name).
# Every company user reads; changing follows the Scheduler (write?). The row is made with the defaults on first read.
module Api
  module V1
    class FleetPlanSettingsController < BaseController
      # GET /fleet_plan/settings
      def show
        authorize FleetPlanSetting
        render_data FleetPlanSetting.current, FleetPlanSettingBlueprint, can_edit: policy(FleetPlanSetting).update?
      end

      # PATCH /fleet_plan/settings { target_small, target_mid, target_big, stretch_pct, use_records_energy, use_records_maintenance,
      #   fixed: { line: { s, m, b, use_records } }, rates: { energy: { s: { energy, maintenance }, m: { ... }, b: { ... } } },
      #   shared: [{ name, amount }], depot: { address, lat, lng } } — only what is sent changes.
      def update
        authorize FleetPlanSetting
        setting = FleetPlan::SaveSettings.call(setting: FleetPlanSetting.current, attributes: settings_params)
        render_data setting, FleetPlanSettingBlueprint, can_edit: true
      end

      private

      def settings_params
        params.permit(:target_small, :target_mid, :target_big, :stretch_pct, :use_records_energy, :use_records_maintenance, fixed: {}, rates: {}, shared: %i[name amount], depot: %i[address lat lng])
      end
    end
  end
end
