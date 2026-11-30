# Driver app My Earnings (V2 24/11/2026, B4–B6), Eric Pang: one-off runs on his PD997M in the two months before this
# one (driven, so completed). The earlier month is confirmed in HR > Earnings (statement "Confirmed by"), last month waits
# for the company (statement "Provisional"); this month one run is on hold (issue raised). Tony Tan is managed by Hup
# Seng, so his app answers "paid by your own company". SimpleDrive keeps the default This Month and Confirmed Months.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  eric = Driver.kept.active.find_by!(phone: "+6592104100")
  bus = Vehicle.kept.find_by!(plate: "PD997M")
  type = VehicleType.find_by!(key: "van")
  client = Client.kept.find_by!(name: "Google Asia Pacific")
  mbc = { name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993 }
  places = [
    [ "Changi Airport to MBC", "09:00", "09:50", 1, { name: "Changi Airport T3", address: "65 Airport Boulevard, Singapore 819663", lat: 1.3556, lng: 103.9866 } ],
    [ "Raffles Place to MBC", "13:00", "13:40", 1, { name: "Raffles Place MRT", address: "5 Raffles Place, Singapore 048618", lat: 1.2840, lng: 103.8514 } ],
    [ "Jurong Island Site Visit", "15:00", "17:30", 1.5, { name: "Jurong Island Checkpoint", address: "1 Jurong Island Highway, Singapore 627877", lat: 1.2896, lng: 103.6998 } ]
  ]
  this_month = Date.current.beginning_of_month

  [ 2, 1 ].each do |back|
    month = this_month << back
    days = (month..month.end_of_month).reject { |d| d.saturday? || d.sunday? }.each_slice(2).map(&:first).first(9)
    days.each_with_index do |day, i|
      label = "seed-earnings-#{day.strftime('%Y%m%d')}"
      next if Trip.kept.exists?(label:)

      title, from, to, value, place = places[i % places.size]
      Trips::Save.call(trip: Trip.new(label:), user: ops, attributes: {
        kind: "ad_hoc", client_id: client.id, title:, starts_on: day, start_time: from, end_time: to, price: 90, pax: 8, trip_value: value,
        stops_attributes: [ place.merge(position: 0, use: "pu"), mbc.merge(position: 1, use: "do") ],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
      })
    end
  end
  Occurrences::Complete.call

  confirmed = this_month << 2
  unless DriverPayMonth.exists?(driver: eric, month: confirmed)
    out = Pay::DriverMonth.call(driver: eric, month: confirmed)
    raise "Earnings sample: #{confirmed.strftime('%b %Y')} can't be confirmed for Eric (#{Pay::ConfirmMonth.blocker(out)})" if Pay::ConfirmMonth.blocker(out)

    Pay::ConfirmMonth.call(driver: eric, month: confirmed, user: ops)
  end

  mine = TripOccurrence.visible.in_month(this_month).where(driver: eric, kind: "ad_hoc", date: ...Date.current)
  if mine.where.not(issue_raised_at: nil).none? && (held = mine.completed.order(:date, :start_time).first)
    Occurrences::Edit.new(held, ops).raise_issue!("Client says the bus arrived 20 minutes late. Checking the GPS record")
  end
  puts "  Earnings samples: Eric #{confirmed.strftime('%b')} confirmed, #{(this_month << 1).strftime('%b')} to confirm, " \
       "#{mine.where.not(issue_raised_at: nil).count} run on hold this month"
end
