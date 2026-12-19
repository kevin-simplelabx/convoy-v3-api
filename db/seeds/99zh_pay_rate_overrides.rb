# V5-E1: Pay Rate Override samples for SimpleDrive (HR > Drivers). Eric Pang's bus is in the workshop this week, so he is paid
# as a Coach; Frankie Ho was hired as a coach driver, so he is paid at least the Coach rate from the 1st of the month. The
# legacy row (no reason) is Ah Beng's, from 70_pay. Written once: a driver with an override that has a reason is left alone.
with_company("SD") do
  ops = User.find_by(email: "ops@simpledrive.sg")
  coach = SeedFiles.vehicle_types(ActsAsTenant.current_tenant).where("seats >= 40").order(:seats).first
  today = Date.current
  samples = [
    [ "Eric Pang", { mode: "as", reason: "shop", note: "PD997M is in for repair, so he drives a 13-seater this week", starts_on: today - 3, ends_on: today + 3 } ],
    [ "Frankie Ho", { mode: "min", reason: "grade", note: nil, starts_on: today.beginning_of_month, ends_on: nil } ]
  ]
  samples.each do |name, attrs|
    driver = Driver.kept.find_by(name:)
    next if coach.nil? || driver.nil? || driver.pay_rate_overrides.where.not(reason: nil).exists?

    driver.pay_rate_overrides.where(starts_on: attrs[:starts_on]).delete_all # an old row on that day would clash
    driver.pay_rate_overrides.create!(attrs.merge(company_id: driver.company_id, vehicle_type: coach, set_by: ops, set_at: Time.current))
    DriverPayRateOverride.recut!(driver.id)
  end
end
