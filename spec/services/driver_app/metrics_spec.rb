require "rails_helper"

# Driver app metrics (Company Profile, Career Metrics; API-ISSUES #38): a record counts its completed runs from the day the
# driver joined to the day they left; distance only from runs with a GPS summary.
RSpec.describe DriverApp::Metrics do
  let(:company) { create(:company) }

  def run(driver, date, km: nil)
    within_tenant(company) do
      occ = TripOccurrence.create!(trip: @trip ||= create(:trip), date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8),
                                   ends_at: date.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "TID-#{date}", driver:, trip_value: 1,
                                   run_key: "r#{driver.id}#{date}", slot_no: 1, status: "completed")
      OccurrenceTripSummary.create!(occurrence_id: occ.id, occurrence_date: occ.date, distance_km: km) if km
    end
  end

  it "counts the runs while the driver was with the company, and GPS distance only" do
    driver = within_tenant(company) { create(:driver, joined_at: Time.zone.local(2026, 10, 19, 9), left_at: Time.zone.local(2026, 11, 20, 17)) }
    run(driver, Date.new(2026, 9, 7), km: 30)   # before joining
    run(driver, Date.new(2026, 10, 19), km: 12.5)
    run(driver, Date.new(2026, 11, 3))          # no GPS: counted, no distance
    run(driver, Date.new(2026, 11, 20), km: 8)
    run(driver, Date.new(2026, 11, 21), km: 40) # after leaving

    expect(described_class.call(members: [ driver ])).to eq("driver-#{driver.id}" => { trips: 3, hours: 3.0, km: 20.5 })
  end

  it "counts every run of a record with no joined date (added by the office)" do
    driver = within_tenant(company) { create(:driver, joined_at: nil) }
    run(driver, Date.new(2026, 9, 7), km: 30)

    expect(described_class.call(members: [ driver ])).to eq("driver-#{driver.id}" => { trips: 1, hours: 1.0, km: 30.0 })
  end
end
