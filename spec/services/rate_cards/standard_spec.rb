require "rails_helper"

# The starting card (prototype bookings.js rcStd): rates step with the body's seats, VIP layouts 40% above their body.
RSpec.describe RateCards::Standard do
  let(:van) { build_stubbed(:vehicle_type, seats: 13) }
  let(:coach) { build_stubbed(:vehicle_type, seats: 45) }
  let(:premium) { build_stubbed(:vehicle_type, seats: 23, vip: true, body_seats: 45) }
  let(:mpvv) { build_stubbed(:vehicle_type, seats: 6, vip: true) }

  it "prices each type's periods from its body, VIP x1.4, and keeps the add-on charges stepping by seats" do
    out = described_class.new([ van, coach, premium, mpvv ], 55).params("Standard Rates", "")
    off_peak = out[:periods].find { it[:name] == "Off Peak" }[:rates].to_h { [ it[:vehicle_type_id], it.values_at(:trip_rate, :hourly_rate) ] }
    expect(off_peak).to eq(van.id => [ 55, 45 ], coach.id => [ 135, 93 ], premium.id => [ 189, 130 ], mpvv.id => [ 77, 63 ])
    stops = out[:stop_fee_amounts].to_h { [ it[:vehicle_type_id], it[:amount] ] }
    expect(stops.values_at(coach.id, premium.id)).to eq([ 23, 14 ])
  end
end
