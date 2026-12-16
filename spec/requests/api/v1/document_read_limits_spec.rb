require "rails_helper"

# Limits on reading with Claude (each read is a paid call): per user (Rack::Attack, switched on here with a memory store
# as the test cache is a null store), per company per day, and per read (pasted text, input tokens).
RSpec.describe "Document read limits" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }

  around do |ex|
    old = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    ex.run
  ensure
    Rack::Attack.cache.store = old
  end

  before do
    travel_to Time.zone.local(2026, 12, 11, 9, 0, 0)
    sign_in_as(user)
  end

  def read!(text = "Pls arrange combi tmr 9am")
    post api_v1_document_reads_path, params: { kind: "trip_message", input_text: text }, as: :json
  end

  it "allows 10 reads a minute per user, then answers 429; another user is not held back" do
    10.times { read! }
    expect(response).to have_http_status(:accepted)
    read!
    expect(response).to have_http_status(:too_many_requests)
    expect(json.dig(:error, :code)).to eq("too_many_requests")

    sign_in_as(create(:user, company:))
    read!
    expect(response).to have_http_status(:accepted)
  end

  it "stops a company at its daily limit, in its own day, and counts failed reads too" do
    stub_const("DocumentRead::DAILY_LIMIT", 2)
    within_tenant(company) { DocumentRead.create!(kind: "trip_message", input_text: "x", user:, status: :failed) }
    read!
    expect(response).to have_http_status(:accepted)

    read!
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to include("used today's 2 reads with Claude")

    travel_to Time.zone.local(2026, 12, 12, 0, 1, 0)
    read!
    expect(response).to have_http_status(:accepted)
  end

  it "refuses pasted text over 20,000 characters" do
    read!("a" * 20_001)

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details, :input_text).to_s).to include("too long to read")
  end

  it "fails a read too big for one call without the paid call" do
    fake_claude.input_tokens = Ai::Extract::MAX_INPUT_TOKENS + 1
    perform_enqueued_jobs { read! }

    get api_v1_document_read_path(json.dig(:data, :id))
    expect(json[:data]).to include(status: "failed", error: "This file is too long to read in one go. Send only the pages you need")
    expect(fake_claude.requests).to be_empty
  end
end
