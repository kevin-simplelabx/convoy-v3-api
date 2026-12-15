# V4-F4: one saved plan version for SimpleDrive (Save Version of Live on today, by ops@), so Version History has a manual row
# next to the one the applied "Term 1 school bus" draft saved. Found by name, so a second run changes nothing.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  name = "Before January changes"
  FleetPlan::SaveVersion.call(name:, date: Date.current, user: ops) unless FleetPlanVersion.exists?(name:)
end
