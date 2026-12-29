require "rails_helper"

# One school fare calculator (V9-R5): the tier or zone of a place, the fare by the sessions ridden, per bill or shared over
# the year, and a 2-way rider with different morning and afternoon stops (V9-E4; cases of the prototype's logic/tests.js:
# near 150 / 95, far 240 / 155 → 240, 195 or 250).
RSpec.describe SchoolFares::Calculator do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }
  let(:school) { within_tenant(company) { School.create!(name: "St. Stephen's School", lat: 1.3138, lng: 103.9283) } }
  let(:year) do
    within_tenant(company) do
      AcademicYears::Create.call(school:, start_year: 2027, start_month: 1).tap do |y|
        y.terms.first.update!(starts_on: "2027-01-04", ends_on: "2027-05-28")
        y.terms.second.update!(starts_on: "2027-06-28", ends_on: "2027-11-19")
        SchoolSetup.lock!(school:, year: y, section: :calendar, user:)
      end
    end
  end
  let(:near) { SchoolFares::Place.of({ postal: "460101", lat: 1.3200, lng: 103.9283 }) } # 0.7 km
  let(:far) { SchoolFares::Place.of({ postal: "520300", lat: 1.3600, lng: 103.9283 }) } # 5.2 km
  let(:monthly) do
    { payer: "parents", basis: "distance", trip: "both", cycle: "month", months: (1..11).to_a, distribution: "bill", one_way: { type: "custom" },
      tiers: [ { max_km: 2, fare: 150, one_way_fare: 95 }, { fare: 240, one_way_fare: 155 } ] }
  end

  around { |example| within_tenant(company) { example.run } }

  def calc(**over) = described_class.new(FareTables::Save.call(year, monthly.merge(over), user:).reload, school)

  def quote(calc, pickup: near, dropoff: pickup, sessions: %w[am pm], on: Date.new(2027, 3, 1)) = calc.quote(pickup:, dropoff:, sessions:, on:)

  it "charges a monthly fare as entered when the table is per bill, and spreads a year's fare over the bills only when shared" do
    c = calc
    expect(quote(c)).to have_attributes(amount: 150, unit: "month", km: 0.8, tier_index: 0, label: "0 to 2 km", rule_text: nil, parts: nil)
    expect(quote(c, pickup: far).amount).to eq(240)
    expect(quote(c, sessions: %w[am]).amount).to eq(95)
  end

  it "spreads a fare entered for the year" do
    expect(quote(calc(distribution: "equal")).amount).to eq(13.64) # 150 / 11 months
  end

  it "adds up different morning and afternoon stops by the school's rule" do
    results = { nil => [ 240, nil ], "higher" => [ 240, nil ], "half_each" => [ 195, [ 75, 120 ] ], "two_one_way" => [ 250, [ 95, 155 ] ] }.map do |rule, expected|
      SchoolSetup.unlock!(school:, year:, section: :fares) if year.lock_of(:fares)
      year.setup_locks.reset
      q = quote(calc(different_stops: rule), dropoff: far)
      [ [ q.amount, q.parts ], expected ]
    end
    expect(results.map(&:first)).to eq(results.map(&:last))
  end

  it "says how the two places add up, with the prices of each place" do
    q = quote(calc(different_stops: "half_each"), dropoff: far)
    expect(q).to have_attributes(rule: "half_each", rule_text: "Half of each fare: S$75.00 + S$120.00", label: "0 to 2 km and Above 2 km", tier_index: 1)
    expect(q.places.map { it.slice(:session, :km, :tier, :fares) }).to eq([ { session: "AM", km: 0.8, tier: 1, fares: { two: 150, one: 95 } },
                                                                           { session: "PM", km: 5.2, tier: 2, fares: { two: 240, one: 155 } } ])
  end

  it "keeps one fare for the same postal code, a place within 50 m, and a 1-way rider" do
    c = calc(different_stops: "two_one_way")
    close = SchoolFares::Place.of({ postal: "460102", lat: 1.3203, lng: 103.9283 })
    expect(quote(c, dropoff: SchoolFares::Place.of({ postal: "460101", lat: 1.36, lng: 103.9283 }))).to have_attributes(amount: 150, rule: nil)
    expect(quote(c, dropoff: close)).to have_attributes(amount: 150, rule: nil)
    expect(quote(c, dropoff: far, sessions: %w[pm])).to have_attributes(amount: 155, rule: nil)
  end

  it "uses the higher 2-way fare when a 1-way price is missing, and rounds each half to the cent" do
    c = calc(different_stops: "two_one_way", tiers: [ { max_km: 2, fare: 150, one_way_fare: 0 }, { fare: 240, one_way_fare: 155 } ])
    expect(quote(c, dropoff: far)).to have_attributes(amount: 240, parts: nil, rule_text: "Different morning and afternoon stops: the higher fare applies")
  end

  it "rounds each half to the cent" do
    c = calc(different_stops: "half_each", tiers: [ { max_km: 2, fare: 100.01, one_way_fare: 60 }, { fare: 200.01, one_way_fare: 120 } ])
    expect(quote(c, dropoff: far)).to have_attributes(amount: BigDecimal("150.02"), parts: [ BigDecimal("50.01"), BigDecimal("100.01") ])
  end

  it "adds the AM fare of the pick-up and the PM fare of the drop-off when they are priced separately" do
    c = calc(trip: "ampm", different_stops: "half_each", tiers: [ { max_km: 2, fare: 80, pm_fare: 90 }, { fare: 120, pm_fare: 140 } ])
    expect(quote(c, dropoff: far)).to have_attributes(amount: 220, rule_text: "Morning and afternoon fares: S$80.00 + S$140.00")
    expect(quote(c).amount).to eq(170)
  end

  it "prices by zone; a home outside every zone, or not on the map, has no quote but is billed at the last tier" do
    c = calc(basis: "zone", tiers: [ { name: "East", sectors: "46", fare: 150, one_way_fare: 95 }, { name: "Rest", sectors: "01", fare: 240, one_way_fare: 155 } ])
    expect(quote(c)).to have_attributes(amount: 150, label: "East")
    expect(quote(c, pickup: far)).to be_nil
    expect(c.fare(pickup: far, dropoff: far, sessions: %w[am pm]).std[:periods].first).to eq(240)
  end

  it "has no quote for a home that is not on the map, nor when the school pays by bus" do
    nowhere = SchoolFares::Place.of({ postal: "460101" })
    c = calc
    expect(quote(c, pickup: nowhere)).to be_nil
    expect(c.fare(pickup: nowhere, dropoff: nowhere, sessions: %w[am pm]).tier_index).to eq(1)
    c.table.payer = "bus"
    expect(quote(c)).to be_nil
  end

  it "takes the bill a date falls in, the next one between two bills, the first before and after them all" do
    terms = calc.then { |c| described_class.new(c.table.tap { it.cycle = "period" }, school) }
    expect([ "2026-12-01", "2027-03-01", "2027-06-10", "2027-07-01", "2027-12-01" ].map { terms.period_index(Date.parse(it)) }).to eq([ 0, 0, 1, 1, 0 ])
    months = described_class.new(terms.table.tap { it.assign_attributes(cycle: "month", months: [ 1, 2, 7 ]) }, school)
    expect(months.period_index(Date.new(2027, 6, 1))).to eq(2) # no bill in June: July's
  end

  it "charges a fare agreed with the parent on every bill the table charges, whatever the bus" do
    c = calc
    agreed = SchoolFares::RiderPlaces::Agreed.new(amount: 460.to_d, month: true)
    f = c.fare(pickup: near, dropoff: near, sessions: %w[am pm], agreed:)
    expect([ f.std[:periods].uniq, f.small, f.sizes, f.label ]).to eq([ [ 460 ], nil, [], "0 to 2 km" ])
    expect(c.fare(pickup: near, dropoff: near, sessions: %w[am pm], agreed: agreed.with(month: false)).std[:periods].uniq).to eq([ 150 ]) # agreed a term
  end
end
