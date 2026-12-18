require "rails_helper"

RSpec.describe Geo::Photon do
  subject(:client) { described_class.new }

  it "lists the places Photon finds" do
    body = { "features" => [ { "geometry" => { "coordinates" => [ 103.85, 1.29 ] }, "properties" => { "name" => "Loron", "postcode" => "123456" } } ] }
    allow(Faraday).to receive(:get).and_return(instance_double(Faraday::Response, success?: true, body: body.to_json))
    expect(client.search_text("loron")).to eq([ { lat: 1.29, lng: 103.85, address: "123456", name: "Loron", postal: "123456" } ])
  end

  it "answers nothing when Photon cannot be reached" do
    allow(Faraday).to receive(:get).and_raise(Faraday::ConnectionFailed, "down")
    expect(client.search_text("loron")).to eq([])
  end

  it "finds the place at a position" do
    body = { "features" => [ { "geometry" => { "coordinates" => [ 103.85, 1.29 ] }, "properties" => { "name" => "ION", "street" => "Orchard Turn", "housenumber" => "2" } } ] }
    allow(Faraday).to receive(:get).and_return(instance_double(Faraday::Response, success?: true, body: body.to_json))
    expect(client.reverse(1.29, 103.85)).to include(name: "ION", address: "2 Orchard Turn")
  end
end
