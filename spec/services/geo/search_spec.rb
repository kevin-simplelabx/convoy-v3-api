require "rails_helper"

RSpec.describe Geo::Search do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  it "keeps a OneMap answer for the next time" do
    fake_one_map.add("238801", 1.3, 103.8, "313 Orchard Road")
    2.times { described_class.call(text: "Orchard") }
    expect(fake_one_map.searches).to eq(%w[Orchard])
  end

  it "does not keep a Photon answer" do
    fake_one_map.down = true
    photon = instance_double(Geo::Photon, search_text: [])
    Geo::Photon.client = photon
    2.times { described_class.call(text: "orchard") }
    expect(photon).to have_received(:search_text).twice
  ensure
    Geo::Photon.client = nil
  end
end
