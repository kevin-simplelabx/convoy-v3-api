require "rails_helper"

RSpec.describe OperatorDriver, :tenant do
  let(:operator) { create(:operator) }
  let(:bus) { create(:vehicle, operator:) }
  let(:other_bus) { create(:vehicle, operator:) }

  it "swaps with the driver already on the bus" do
    a = create(:operator_driver, operator:, vehicle: bus)
    b = create(:operator_driver, operator:, vehicle: other_bus)

    a.assign_vehicle!(other_bus)
    expect([ a.reload.vehicle, b.reload.vehicle ]).to eq([ other_bus, bus ])
  end

  it "only sits on a bus of its own operator" do
    other = create(:vehicle, operator: create(:operator))
    expect(build(:operator_driver, operator:, vehicle: other)).not_to be_valid
  end

  it "leaves the bus when no longer active" do
    a = create(:operator_driver, operator:, vehicle: bus)
    a.update!(status: :past)
    expect(a.vehicle).to be_nil
  end
end
