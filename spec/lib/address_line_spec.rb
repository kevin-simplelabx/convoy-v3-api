require "rails_helper"

RSpec.describe AddressLine do
  it "leaves the address out when it is the same as the name (route.js test)" do
    expect(described_class.distinct("8 Marina View", "8 Marina View, Singapore 018960")).to be_nil
    expect(described_class.distinct("Raffles Place MRT", "5 Raffles Place, Singapore 048618")).to eq("5 Raffles Place, Singapore 048618")
    expect(described_class.distinct("Tampines Mall, 4 Tampines Central 5, Singapore 529510", "4 Tampines Central 5, Singapore 529510")).to be_nil
    expect(described_class.distinct("Lobby B", "")).to be_nil
    expect(described_class.distinct("8 Marina View", "Singapore 018960")).to eq("Singapore 018960")
  end

  it "ignores capitals and punctuation, and a nil name or address" do
    expect(described_class.distinct("8 MARINA VIEW!", "8 marina view")).to be_nil
    expect(described_class.distinct(nil, "8 Marina View")).to eq("8 Marina View")
    expect(described_class.distinct("X", nil)).to be_nil
  end

  it "leaves out a bare postal code the name already holds" do
    expect(described_class.distinct("Block 5, S018960", "Singapore 018960")).to be_nil
  end

  it "joins name and address without a gap" do
    expect(described_class.join("8 Marina View", "8 Marina View, Singapore 018960")).to eq("8 Marina View")
    expect(described_class.join("Lobby B", "5 Raffles Place")).to eq("Lobby B, 5 Raffles Place")
    expect(described_class.join(nil, "5 Raffles Place")).to eq("5 Raffles Place")
  end
end
