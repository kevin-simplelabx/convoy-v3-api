require "rails_helper"

RSpec.describe PhoneNormalizer do
  it "stores E.164 in the current company's region, Singapore with none" do
    expect(described_class.call("9188 2045")).to eq("+6591882045")
    expect(described_class.call("0912 345 678", region: "TW")).to eq("+886912345678")
    ActsAsTenant.with_tenant(build(:company, country: "TW")) do
      expect(described_class.free("0912 345 678")).to eq("+886912345678")
      expect(described_class.free("+65 9188 2045")).to eq("+6591882045")
    end
  end

  it "keeps what it can't read in a free field, and formats only E.164" do
    expect(described_class.free("Ask  the guard, ext 12")).to eq("Ask the guard, ext 12")
    expect(described_class.free("")).to be_nil
    expect(described_class.display("+6591882045")).to eq("+65 9188 2045")
    expect(described_class.display("front desk")).to eq("front desk")
    expect(described_class.display(nil)).to be_nil
  end

  it "normalizes contact fields on assignment and in lookups" do
    ActsAsTenant.current_tenant = build(:company, country: "SG")
    expect(Attendant.new(phone: "9188 2045").phone).to eq("+6591882045")
    expect(TripStopStudent.new(phone: "91882045", phone2: "").attributes.values_at("phone", "phone2")).to eq([ "+6591882045", nil ])
    expect(Trip.new(requestor_phone: "6688 8888", guest_phone: "+886 912 345 678").attributes.values_at("requestor_phone", "guest_phone"))
      .to eq([ "+6566888888", "+886912345678" ])
  ensure
    ActsAsTenant.current_tenant = nil
  end

  it "uses the company's own region for its ops numbers" do
    company = create(:company)
    company.update!(country: "SG", ops_phone: "6123 4567")
    expect(company.reload.ops_phone).to eq("+6561234567")
  end

  describe "Convoy App mobiles" do
    it "takes any country; Singapore needs 8 digits starting with 8 or 9" do
      expect(AppIdentity.normalize_mobile("9188 2045")).to eq("+6591882045")
      expect(AppIdentity.normalize_mobile("+60 12 345 6789")).to eq("+60123456789")
      expect(AppIdentity.valid_mobile?("+60123456789")).to be(true)
      expect(AppIdentity.valid_mobile?("+6591882045")).to be(true)
      expect(AppIdentity.valid_mobile?("+6561234567")).to be(false)
      expect(AppIdentity.valid_mobile?("+6012")).to be(false)
      expect(AppIdentity.valid_mobile?("0123456789")).to be(false)
    end

    it "formats and masks a foreign number" do
      identity = AppIdentity.new(kind: "mobile", value: "+60123456789")
      expect(identity.display).to eq("+60 12-345 6789")
      expect(ConvoyApp.masked(identity)).to eq("+60 **** 789")
      expect(ConvoyApp.masked(AppIdentity.new(kind: "mobile", value: "+6591882045"))).to eq("+65 **** 2045")
    end
  end
end
