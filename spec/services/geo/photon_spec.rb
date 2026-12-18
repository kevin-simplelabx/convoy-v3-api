require "rails_helper"

RSpec.describe Geo::Photon do
  subject(:client) { described_class.new }

  it "lists the places Photon finds" do
    body = { "features" => [ { "geometry" => { "coordinates" => [ 103.85, 1.29 ] }, "properties" => { "name" => "Loron", "postcode" => "123456" } } ] }
    allow(Faraday).to receive(:get).and_return(instance_double(Faraday::Response, success?: true, body: body.to_json))
    expect(client.search_text("loron")).to eq([ { lat: 1.29, lng: 103.85, address: "Loron, 123456" } ])
  end

  it "answers nothing when Photon cannot be reached" do
    allow(Faraday).to receive(:get).and_raise(Faraday::ConnectionFailed, "down")
    expect(client.search_text("loron")).to eq([])
  end
end
