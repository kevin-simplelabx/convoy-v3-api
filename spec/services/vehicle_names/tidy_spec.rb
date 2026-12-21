require "rails_helper"

RSpec.describe VehicleNames::Tidy do
  def tidy(text, kind = :model) = described_class.call(text, kind:)

  [
    [ "TOYOTA", :make, "Toyota" ], [ "MERCEDES-BENZ", :make, "Mercedes-Benz" ], [ "MAN", :make, "MAN" ], [ "BYD", :make, "BYD" ],
    [ "KING LONG", :make, "King Long" ], [ "HIACE COMMUTER", :model, "HiAce Commuter" ], [ "ZK6117H", :model, "ZK6117H" ],
    [ "COASTER BB58", :model, "Coaster BB58" ], [ "SPRINTER 516 CDI", :model, "Sprinter 516 CDI" ],
    [ "ALPHARD 2.5 SC", :model, "Alphard 2.5 SC" ], [ "  hiace   super  ", :model, "HiAce Super" ], [ "", :model, "" ]
  ].each do |text, kind, expected|
    it "tidies #{text.inspect} (#{kind}) to #{expected.inspect}" do
      expect(tidy(text, kind)).to eq(expected)
    end
  end

  it "capitalises an unknown word and keeps a hyphenated one in parts" do
    expect(tidy("ZEPHYR TRIM-LINE")).to eq("Zephyr Trim-Line")
  end

  describe "learning from the company's vehicles" do
    let(:company) { create(:company) }

    it "uses a mixed-case word typed on another vehicle, over the list and per field" do
      within_tenant(company) do
        create(:vehicle, make: "Toyota", model: "Hiace Plus", plate: "PD1111A")
        create(:vehicle, make: "Gillig", model: "ZephYr", plate: "PD2222B")
        expect(tidy("HIACE ZEPHYR")).to eq("HiAce ZephYr")
        expect(tidy("ZEPHYR", :make)).to eq("Zephyr")
        expect(tidy("GILLIG", :make)).to eq("Gillig")
      end
    end
  end
end
