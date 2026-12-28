# V9-B1: a rate plan and a rate card with overlaps nobody has checked, for Priority and Coverage.
# Rate plan "Airport Drivers": Peak runs from Saturday night into Sunday and is above it ("Peak and Sunday both cover ..."),
# and Early Bird is never used (Day is above it and covers all of it). Rate card "Events Rates": the PH period is below the
# all-day one, so it is never used on a holiday.
with_company("SD") do
  owner = User.find_by!(email: "ops@simpledrive.sg")
  types = SeedFiles.vehicle_types(Company.find_by!(code: "SD")).order(:seats).to_a
  week = %w[mon tue wed thu fri sat]

  unless PayRatePlan.kept.exists?(name: "Airport Drivers")
    rates = ->(add) { types.map { |t| Pay::Samples.base_rate(t.seats).then { |trip, hour| { vehicle_type_id: t.id, per_trip: trip + add, per_hour: hour + add } } } }
    period = ->(name, days, from, to, add) { { name:, days:, ranges: [ { start_time: from, end_time: to } ], rates: rates.(add) } }
    PayRatePlans::Save.call(plan: PayRatePlan.new, user: owner, params: {
      name: "Airport Drivers", description: "Airport shifts, days and nights", vehicle_type_ids: types.map(&:id),
      periods: [ period.("Public Holiday", %w[ph], "00:00", "23:59", 6), period.("Day", week, "06:00", "19:00", 0),
                 period.("Peak", week, "19:00", "06:00", 3), period.("Sunday", %w[sun], "00:00", "23:59", 5), period.("Early Bird", %w[mon tue wed thu fri], "06:00", "08:00", 1) ]
    })
  end

  unless RateCard.exists?(name: "Events Rates")
    rates = ->(add) { types.map { |t| { vehicle_type_id: t.id, trip_rate: 60 + t.seats + add, hourly_rate: 45 + t.seats + add } } }
    period = ->(name, days, from, to, add) { { name:, days:, ranges: [ { starts_at: from, ends_at: to } ], rates: rates.(add) } }
    RateCards::Save.call(card: RateCard.new, user: owner, params: {
      name: "Events Rates", description: "Weddings, dinners and dance events", vehicle_type_ids: types.map(&:id),
      periods: [ period.("All Week", week + [ "sun" ], "00:00", "23:59", 0), period.("Public Holiday", %w[ph], "00:00", "23:59", 25) ]
    })
  end
end
