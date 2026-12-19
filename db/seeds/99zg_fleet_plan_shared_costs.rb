# V5-C1: Plan > Shared Fixed Costs for SimpleDrive (office rent, ops staff, software). Written once: a company that already has any
# shared cost (typed in Goals and Costs) is left alone.
with_company("SD") do
  setting = FleetPlanSetting.current
  if setting.shared_costs.none?
    FleetPlan::SaveSettings.call(setting:, attributes: { shared: [ { name: "Office rent", amount: 6000 }, { name: "Ops staff", amount: 9000 }, { name: "Software", amount: 800 } ] })
  end
end
