require "rails_helper"

# V4-F1: where a bus parks (Home), the energy cost per km (FuelPerKm) and the fixed costs from a bus's own records (FixedFromRecords).
RSpec.describe "FleetPlan services" do
  let(:company) { create(:company) }
  let(:today) { Date.new(2026, 12, 15) }
  let(:config) { FleetPlan::Config.default }

  around { |example| within_tenant(company) { example.run } }

  describe FleetPlan::Home do
    let(:bus) { create(:vehicle, plate: "PD3318K") }
    let(:driver) { create(:driver, name: "Eric Pang") }

    def depot(vehicle, starts_on, address = "Sengkang depot", pin: [ 1.39, 103.89 ])
      vehicle.depots.create!(address:, starts_on:, lat: pin&.first, lng: pin&.last, company_id: company.id)
    end

    def parking(driver, starts_on, address = "Bedok car park", pin: [ 1.33, 103.93 ])
      driver.parkings.create!(address:, starts_on:, lat: pin&.first, lng: pin&.last, company_id: company.id)
    end

    it "is nothing when no place is set anywhere" do
      expect(described_class.call(vehicle: bus, date: today)).to be_nil
    end

    it "falls back to the company depot, with or without a pin" do
      company.update!(depot_address: "Tuas depot", depot_lat: 1.3, depot_lng: 103.6)
      place = described_class.call(vehicle: bus, date: today)
      expect(place).to have_attributes(source: "company", label: "Company depot", address: "Tuas depot", point: [ 1.3, 103.6 ])
      company.update!(depot_address: "Tuas depot 2")
      expect(described_class.call(vehicle: bus, date: today)).to have_attributes(pinned?: false, point: nil)
    end

    it "uses the bus's own depot before the company depot, the latest one that has started" do
      company.update!(depot_address: "Tuas depot", depot_lat: 1.3, depot_lng: 103.6)
      depot(bus, Date.new(2026, 1, 1), "Old depot")
      depot(bus, Date.new(2026, 12, 1), "New depot")
      depot(bus, Date.new(2027, 1, 1), "Future depot")
      expect(described_class.call(vehicle: bus, date: today)).to have_attributes(source: "vehicle", label: "Depot", address: "New depot")
      expect(described_class.call(vehicle: bus, date: Date.new(2026, 6, 1))).to have_attributes(address: "Old depot")
      expect(described_class.call(vehicle: bus, date: Date.new(2025, 6, 1))).to have_attributes(source: "company")
    end

    it "uses the default driver's parking in use that day before the depot, and the depot on days with no default driver" do
      depot(bus, Date.new(2026, 1, 1))
      parking(driver, Date.new(2026, 1, 1), "Bedok car park")
      parking(driver, Date.new(2026, 12, 20), "Tampines car park")
      bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 12, 10))
      expect(described_class.call(vehicle: bus, date: today)).to have_attributes(source: "driver", who: "Eric Pang", label: "Eric Pang's parking", address: "Bedok car park", driver_id: driver.id)
      expect(described_class.call(vehicle: bus, date: Date.new(2026, 12, 21))).to have_attributes(address: "Tampines car park")
      expect(described_class.call(vehicle: bus, date: Date.new(2026, 12, 9))).to have_attributes(source: "vehicle", address: "Sengkang depot")
    end

    it "a driver with no parking place leaves the bus at its depot; a parking with no pin still wins (no legs)" do
      depot(bus, Date.new(2026, 1, 1))
      bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 12, 1))
      expect(described_class.call(vehicle: bus, date: today)).to have_attributes(source: "vehicle")
      parking(driver, Date.new(2026, 12, 1), "Typed, not picked", pin: nil)
      expect(described_class.call(vehicle: bus, date: today)).to have_attributes(source: "driver", pinned?: false)
    end

    it "names a parking after the name in brackets when the driver's name has one" do
      nick = create(:driver, name: "Tan Wei Jie (Alex)")
      parking(nick, Date.new(2026, 1, 1))
      bus.driver_schedules.create!(driver: nick, starts_on: Date.new(2026, 12, 1))
      expect(described_class.call(vehicle: bus, date: today)).to have_attributes(label: "Alex's parking", who: "Tan Wei Jie (Alex)")
    end

    it "gives operator buses nothing, and works out many buses together" do
      operator = create(:operator)
      theirs = create(:vehicle, plate: "PC7475L", operator:)
      company.update!(depot_address: "Tuas depot", depot_lat: 1.3, depot_lng: 103.6)
      other = create(:vehicle, plate: "PD4472H")
      other.driver_schedules.create!(driver:, starts_on: Date.new(2026, 12, 1))
      parking(driver, Date.new(2026, 12, 1))
      all = described_class.many([ bus, theirs, other ], today)
      expect(all[bus.id]).to have_attributes(source: "company")
      expect(all[theirs.id]).to be_nil
      expect(all[other.id]).to have_attributes(source: "driver")
    end
  end

  describe FleetPlan::FuelPerKm do
    let(:bus) { create(:vehicle, plate: "PD997M", seats: 13) }

    def fill(date, odometer, cost, kind: "diesel")
      FuelEntry.create!(vehicle: bus, date:, kind:, quantity: 40, cost:, odometer:)
    end

    it "uses the rate table when the bus has no usable log" do
      expect(described_class.call(vehicle: bus, config:, today:)).to include(energy_type: "diesel", energy_rate: 0.35, maintenance_rate: 0.08, source: "rate", fills: nil)
    end

    it "uses its own log: 3+ fills with odometer in 90 days and 300+ km, the first fill only sets the start" do
      fill(today - 60, 10_000, 90)
      fill(today - 30, 10_400, 140)
      fill(today - 2, 10_900, 160)
      r = described_class.call(vehicle: bus, config:, today:)
      expect(r).to include(source: "log", km: 900, fills: 3, maintenance_rate: 0.08)
      expect(r[:energy_rate]).to eq((300.to_d / 900).round(4))
    end

    it "falls back with fewer than 3 fills, under 300 km, or fills older than 90 days" do
      fill(today - 30, 10_000, 90)
      fill(today - 2, 10_900, 160)
      expect(described_class.call(vehicle: bus, config:, today:)[:source]).to eq("rate")
      fill(today - 1, 10_950, 50)
      expect(described_class.call(vehicle: bus, config:, today:)[:source]).to eq("log")
      expect(described_class.call(vehicle: bus, config:, today: today + 80)[:source]).to eq("rate")
      short = create(:vehicle, plate: "PD1125G")
      [ 0, 100, 250 ].each_with_index { |km, i| FuelEntry.create!(vehicle: short, date: today - 10 + i, kind: "diesel", quantity: 10, cost: 30, odometer: 5000 + km) }
      expect(described_class.call(vehicle: short, config:, today:)[:source]).to eq("rate")
    end

    it "costs an electric bus by its charges only, and a hybrid / petrol bus by its own rates" do
      ev = create(:vehicle, plate: "PE1290S", seats: 45, fuel_type: "electric")
      [ [ 20, 1000, 30 ], [ 10, 1200, 50 ], [ 2, 1400, 50 ] ].each { |ago, odo, cost| FuelEntry.create!(vehicle: ev, date: today - ago, kind: "elec", quantity: 90, cost:, odometer: odo) }
      FuelEntry.create!(vehicle: ev, date: today - 1, kind: "diesel", quantity: 90, cost: 500, odometer: 9999)
      expect(described_class.call(vehicle: ev, config:, today:)).to include(energy_type: "electric", source: "log", km: 400, energy_rate: 0.25, maintenance_rate: 0.08)
      expect(described_class.call(vehicle: create(:vehicle, plate: "PC7939R", fuel_type: "hybrid"), config:, today:)).to include(energy_type: "hybrid", energy_rate: 0.26)
      expect(described_class.call(vehicle: create(:vehicle, plate: "PD2185B", fuel_type: "petrol"), config:, today:)).to include(energy_type: "diesel", energy_rate: 0.35)
    end

    it "with no Energy Type set, a bus whose log has charging and no fuel is electric" do
      ev = create(:vehicle, plate: "PE1290S")
      FuelEntry.create!(vehicle: ev, date: today - 1, kind: "elec", quantity: 50, cost: 20)
      expect(described_class.energy_type(ev)).to eq("electric")
      FuelEntry.create!(vehicle: ev, date: today - 1, kind: "diesel", quantity: 50, cost: 20)
      expect(described_class.energy_type(ev)).to eq("diesel")
    end
  end

  describe FleetPlan::FixedFromRecords do
    # today = 15/12/2026: the last full months are Nov, Oct, Sep; the 12 months run Dec 2025 – Nov 2026.
    let(:bus) { create(:vehicle, plate: "PD997M", seats: 13) }

    def cost(category, on, amount, vehicle: bus)
      VehicleFinanceEntry.create!(vehicle:, company_id: company.id, kind: "cost", category:, entry_on: on, amount:, note: "n")
    end

    it "is empty for a bus with no records" do
      expect(described_class.call(vehicle: bus, today:)).to eq({})
    end

    it "parking and washing = last 3 full months / 3; road tax = 12 months / 12; this month is not counted" do
      cost("Parking and ERP", Date.new(2026, 11, 5), 90)
      cost("Parking and ERP", Date.new(2026, 8, 5), 900) # older than 3 months
      cost("Cleaning", Date.new(2026, 9, 3), 60)
      cost("Cleaning", Date.new(2026, 12, 3), 600) # this month, not a full month
      cost("Road Tax", Date.new(2026, 3, 1), 1200)
      expect(described_class.call(vehicle: bus, today:)).to eq("parking" => 30, "washing" => 20, "road_tax" => 100)
    end

    it "insurance = the premium's months in the last 12 / 12, instalment from the loan (cash basis)" do
      VehicleInsurancePolicy.create!(vehicle: bus, insurer: "Income", starts_on: Date.new(2026, 1, 1), ends_on: Date.new(2026, 12, 31), premium: 1200)
      bus.create_financial!(company_id: company.id, funding: "cash", purchase_price: 120_000, bought_on: Date.new(2026, 1, 10))
      r = described_class.call(vehicle: bus, today:)
      expect(r["insurance"]).to eq(((100 * 11).to_d / 12).round(2)) # Jan – Nov of the 12 months; Dec 2025 has none, this month is left out
      expect(r).not_to include("instalment")
    end

    it "a rented bus has the rental price as its instalment, only while the rental runs" do
      rented = create(:vehicle, plate: "PD6604E", seats: 40, ownership_type: "rental")
      rented.create_rental!(company_id: company.id, rental_company: "Lion City", monthly_price: 3200, starts_on: Date.new(2026, 9, 10))
      expect(described_class.call(vehicle: rented, today:)).to include("instalment" => 3200)
      rented.rental.update!(ends_on: Date.new(2026, 11, 30))
      expect(described_class.call(vehicle: rented, today:)).not_to include("instalment")
    end

    it "works out many buses in one go" do
      other = create(:vehicle, plate: "PD4472H")
      cost("Cleaning", Date.new(2026, 10, 3), 30)
      cost("Cleaning", Date.new(2026, 10, 3), 90, vehicle: other)
      expect(described_class.many([ bus, other ], today:)).to eq(bus.id => { "washing" => 10 }, other.id => { "washing" => 30 })
    end
  end
end
