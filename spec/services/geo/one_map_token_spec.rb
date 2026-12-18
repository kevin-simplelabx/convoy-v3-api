require "rails_helper"

RSpec.describe Geo::OneMapToken do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:expiry) { 3.days.from_now.to_i }

  def answer(body, status: 200) = instance_double(Faraday::Response, success?: status < 400, status:, body: body.to_json)

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    stub_const("ENV", ENV.to_h.merge("ONEMAP_EMAIL" => "ops@convoy.sg", "ONEMAP_PASSWORD" => "secret"))
    allow(Faraday).to receive(:post).and_return(answer({ "access_token" => "tok-1", "expiry_timestamp" => expiry.to_s }))
  end

  it "fetches a token with the account in ENV and keeps it" do
    expect(described_class.current).to eq("tok-1")
    expect(described_class.current).to eq("tok-1")
    expect(Faraday).to have_received(:post).once
  end

  it "fetches a new token when the kept one has less than 6 hours left" do
    cache.write(described_class::KEY, { token: "old", expires_at: 2.hours.from_now.to_i })
    expect(described_class.current).to eq("tok-1")
  end

  it "uses the kept token while it has more than 6 hours left" do
    cache.write(described_class::KEY, { token: "kept", expires_at: 2.days.from_now.to_i })
    expect(described_class.current).to eq("kept")
    expect(Faraday).not_to have_received(:post)
  end

  it "fetches a new token after invalidate!" do
    described_class.current
    described_class.invalidate!
    allow(Faraday).to receive(:post).and_return(answer({ "access_token" => "tok-2", "expiry_timestamp" => expiry.to_s }))
    expect(described_class.current).to eq("tok-2")
  end

  it "refresh! replaces a good token" do
    described_class.current
    allow(Faraday).to receive(:post).and_return(answer({ "access_token" => "tok-2", "expiry_timestamp" => expiry.to_s }))
    described_class.refresh!
    expect(described_class.current).to eq("tok-2")
  end

  it "raises Unavailable without the account in ENV" do
    stub_const("ENV", ENV.to_h.except("ONEMAP_EMAIL", "ONEMAP_PASSWORD"))
    expect { described_class.current }.to raise_error(Geo::OneMap::Unavailable, /ONEMAP_EMAIL/)
  end

  it "raises Unavailable when OneMap refuses the account" do
    allow(Faraday).to receive(:post).and_return(answer({ "error" => "bad" }, status: 401))
    expect { described_class.current }.to raise_error(Geo::OneMap::Unavailable, /401/)
  end

  it "raises Unavailable when OneMap sends no token" do
    allow(Faraday).to receive(:post).and_return(answer({}))
    expect { described_class.current }.to raise_error(Geo::OneMap::Unavailable, /no token/)
  end

  it "raises Unavailable when OneMap cannot be reached" do
    allow(Faraday).to receive(:post).and_raise(Faraday::ConnectionFailed, "down")
    expect { described_class.current }.to raise_error(Geo::OneMap::Unavailable, /down/)
  end
end

RSpec.describe OneMapTokenRefreshJob do
  it "gets a new token" do
    allow(Geo::OneMapToken).to receive(:refresh!)
    described_class.perform_now
    expect(Geo::OneMapToken).to have_received(:refresh!)
  end
end
