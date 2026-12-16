require "rails_helper"

RSpec.describe Company do
  subject(:company) { build(:company) }

  it "defaults the operating hours to 05:00-22:00" do
    expect(described_class.new).to have_attributes(operating_from: 300, operating_to: 1320, operating_from_hm: "05:00", operating_to_hm: "22:00")
  end

  it "accepts operating hours as HH:MM and half-hour steps, and a To earlier than From (past midnight)" do
    company.assign_attributes(operating_from: "06:30", operating_to: "02:00")
    expect(company).to be_valid
    expect(company).to have_attributes(operating_from: 390, operating_to: 120)
  end

  it "refuses operating hours with From = To, odd minutes, 24:00 and text" do
    company.assign_attributes(operating_from: "08:00", operating_to: "08:00")
    expect(company).not_to be_valid
    expect(company.errors[:operating_to]).to include("must differ from From")

    [ "08:10", "24:00", "x" ].each do |bad|
      company.assign_attributes(operating_from: "05:00", operating_to: bad)
      expect(company).not_to be_valid, bad
    end
  end
end
