require "rails_helper"

# The real OneMap client (the other specs swap it for FakeOneMap): an answer that is an error is "cannot be reached", not
# "postal code not found", so nothing is cached for a week by mistake.
RSpec.describe Geo::OneMap do
  subject(:client) { described_class.new }

  before { allow(Geo::OneMapToken).to receive(:current).and_return("tok") }

  def answer(body, status: 200) = instance_double(Faraday::Response, success?: status < 400, status:, body: body.to_json)

  it "finds a postal code" do
    allow(Faraday).to receive(:get).and_return(answer({ "results" => [ { "POSTAL" => "455789", "LATITUDE" => "1.3138", "LONGITUDE" => "103.9283", "BLK_NO" => "20", "ROAD_NAME" => "SIGLAP VIEW" } ] }))
    expect(client.search("455789")).to eq(lat: 1.3138, lng: 103.9283, address: "20 SIGLAP VIEW", name: nil, postal: "455789")
  end

  it "answers nil when OneMap does not know the postal code" do
    allow(Faraday).to receive(:get).and_return(answer({ "found" => 0, "results" => [] }))
    expect(client.search("999999")).to be_nil
  end

  it "raises Unavailable when OneMap answers with an error (for example a missing token)" do
    allow(Faraday).to receive(:get).and_return(answer({ "error" => "Authentication token missing.", "found" => 0, "results" => [] }))
    expect { client.search("455789") }.to raise_error(Geo::OneMap::Unavailable, /Authentication token missing/)
  end

  it "does not keep a refused lookup" do
    described_class.client = client
    allow(Faraday).to receive(:get).and_return(answer({ "error" => "Authentication token missing.", "results" => [] }))
    expect { described_class.lookup("455789") }.to raise_error(Geo::OneMap::Unavailable)
    expect(PostalGeocode.where(postal: "455789")).to be_empty
  end

  it "sends the token" do
    allow(Faraday).to receive(:get).and_return(answer({ "results" => [] }))
    client.search("455789")
    expect(Faraday).to have_received(:get).with(anything, anything, "Authorization" => "tok")
  end

  it "asks for a new token and tries once more after a 401" do
    allow(Geo::OneMapToken).to receive(:invalidate!)
    allow(Faraday).to receive(:get).and_return(answer({ "message" => "Unauthorized" }, status: 401),
                                               answer({ "results" => [ { "POSTAL" => "455789", "LATITUDE" => "1.3", "LONGITUDE" => "103.9" } ] }))
    expect(client.search("455789")).to include(lat: 1.3, lng: 103.9)
    expect(Geo::OneMapToken).to have_received(:invalidate!).once
  end

  it "raises Unavailable when the second try is a 401 too" do
    allow(Geo::OneMapToken).to receive(:invalidate!)
    allow(Faraday).to receive(:get).and_return(answer({ "message" => "Unauthorized" }, status: 401))
    expect { client.search("455789") }.to raise_error(Geo::OneMap::Unavailable, /401/)
    expect(Faraday).to have_received(:get).twice
  end

  it "lists the places for a typed text" do
    allow(Faraday).to receive(:get).and_return(answer({ "results" => [ { "LATITUDE" => "1.3", "LONGITUDE" => "103.9", "BLK_NO" => "1", "ROAD_NAME" => "LORONG 1" },
                                                                       { "LATITUDE" => "1.4", "LONGITUDE" => "103.8", "BLK_NO" => "NIL", "ROAD_NAME" => "LORONG 2" } ] }))
    expect(client.search_text("loron", limit: 2).last[:address]).to eq("LORONG 2") # OneMap writes NIL when there is no block number
    expect(client.search_text("loron", limit: 1)).to eq([ { lat: 1.3, lng: 103.9, address: "1 LORONG 1", name: nil, postal: nil } ])
  end

  it "names the building of a place and drops the parts OneMap writes as NIL" do
    allow(Faraday).to receive(:get).and_return(answer({ "results" => [ { "LATITUDE" => "1.3", "LONGITUDE" => "103.9", "BLK_NO" => "NIL", "ROAD_NAME" => "ORCHARD TURN",
                                                                         "BUILDING" => "ION ORCHARD", "POSTAL" => "238801" } ] }))
    expect(client.search_text("ion").first).to include(address: "ORCHARD TURN", name: "ION ORCHARD", postal: "238801")
  end

  it "finds the nearest building to a position" do
    allow(Faraday).to receive(:get).and_return(answer({ "GeocodeInfo" => [ { "BUILDINGNAME" => "ION ORCHARD", "BLOCK" => "2", "ROAD" => "ORCHARD TURN",
                                                                             "POSTALCODE" => "238801", "LATITUDE" => "1.304", "LONGITUDE" => "103.832" } ] }))
    expect(client.reverse(1.304, 103.832)).to eq(lat: 1.304, lng: 103.832, address: "2 ORCHARD TURN", name: "ION ORCHARD", postal: "238801")
  end

  it "answers nil when no building is near the position" do
    allow(Faraday).to receive(:get).and_return(answer({ "GeocodeInfo" => [] }))
    expect(client.reverse(1.0, 103.0)).to be_nil
  end
end
