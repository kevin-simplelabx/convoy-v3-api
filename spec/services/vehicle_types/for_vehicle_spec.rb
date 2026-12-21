require "rails_helper"

# The one rule for a bus's type (prototype fleet.js vtSuggest / vtOf).
RSpec.describe VehicleTypes::ForVehicle, :tenant do
  let!(:list) do
    [ [ "car", "Car", 4 ], [ "mpv", "MPV", 6 ], [ "mpvv", "MPV VIP", 6, nil, true ], [ "mb11", "Minibus", 11, 9 ], [ "van", "Minibus", 13 ],
      [ "mb23", "Medium Bus", 23 ], [ "pc23", "Premium Coach", 23, nil, true, 45 ], [ "c45", "Coach", 45 ] ]
      .each_with_index.to_h do |(key, name, seats, min_seats, vip, body_seats), i|
        [ key, create(:vehicle_type, key:, name:, seats:, min_seats:, vip: vip || false, body_seats:, position: i) ]
      end
  end
  let(:types) { described_class.types }

  it "suggests exact seats, else a range holding them, else the next larger, else the biggest; never a VIP type" do
    expect([ 4, 6, 10, 9, 12, 13, 20, 23, 60 ].map { described_class.suggest(it, types).key })
      .to eq(%w[car mpv mb11 mb11 van van mb23 mb23 c45])
    expect(described_class.suggest(nil, types)).to be_nil
    expect(described_class.suggest(0, types)).to be_nil
  end

  it "skips turned-off types when suggesting" do
    DisabledVehicleType.create!(vehicle_type: list["mb11"])
    expect(described_class.suggest(10, described_class.types).key).to eq("van")
  end

  it "gives the picked type (even turned off), else the suggestion with suggested? true" do
    picked = create(:vehicle, seats: 6, vehicle_type: list["mpvv"])
    plain = create(:vehicle, seats: 6)
    unknown = create(:vehicle, seats: nil)
    DisabledVehicleType.create!(vehicle_type: list["mpvv"])
    fresh = described_class.types

    expect(described_class.of(picked.reload, fresh)).to eq([ list["mpvv"], false ])
    expect(described_class.of(plain, fresh)).to eq([ list["mpv"], true ])
    expect(described_class.of(unknown, fresh)).to eq([ nil, false ])
    expect(described_class.of(nil, fresh)).to eq([ nil, false ])
  end

  it "gives a bus's tyre positions from its type" do
    list["c45"].update!(tyre_layout: "1-2")
    bus = create(:vehicle, seats: 23, vehicle_type: list["c45"])
    expect(bus.tyre_positions).to include("Rear Left Outer", "Spare")
    expect(create(:vehicle, seats: 10).tyre_positions).to eq([ "Front Left", "Front Right", "Rear Left", "Rear Right", "Spare" ])
  end
end
