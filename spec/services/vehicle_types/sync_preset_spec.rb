require "rails_helper"

# Seed 01 (also on production): the preset list, and a built-in type taken off it retired (V6-A3: Double Decker).
RSpec.describe VehicleTypes::SyncPreset do
  let(:company) { create(:company) }

  it "loads the preset with ranges, VIP and body sizes, in the prototype order" do
    described_class.call
    expect(VehicleType.pluck(:key)).to eq(%w[car mpv mpvv mb11 van mb19 mb23 pc23 mc29 c40 c45 c49])
    expect(VehicleType.find_by!(key: "mb11")).to have_attributes(seats: 11, min_seats: 9, vip: false, label: "Minibus | 9–11 seats")
    expect(VehicleType.find_by!(key: "pc23")).to have_attributes(seats: 23, vip: true, body_seats: 45, body: 45, tyre_layout: "1-2")
    expect(VehicleType.find_by!(key: "mpvv")).to have_attributes(vip: true, body: 6)
    expect { described_class.call }.not_to(change { VehicleType.maximum(:updated_at) })
  end

  it "removes an unused retired type with its rates, and keeps a used one as custom" do
    dd = create(:vehicle_type, key: "dd", name: "Double Decker", seats: 89)
    used = create(:vehicle_type, key: "old", name: "Old Bus", seats: 70)
    within_tenant(company) do
      card = RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Std", types: [ dd ]))
      DisabledVehicleType.create!(vehicle_type: dd)
      expect(RateCardRate.where(vehicle_type: dd)).to exist
      create(:vehicle, seats: 70, vehicle_type: used)
      expect(card.reload.vehicle_types).to eq([ dd ])
    end

    out = described_class.call
    expect(out).to eq(kept: [ "old" ], removed: [ "dd" ])
    expect(VehicleType.exists?(key: "dd")).to be(false)
    expect(RateCardRate.unscoped.where(vehicle_type_id: dd.id)).not_to exist
    expect(DisabledVehicleType.unscoped.where(vehicle_type_id: dd.id)).not_to exist
    expect(used.reload.custom).to be(true)
    expect(described_class.call).to eq(kept: [], removed: [])
  end
end
