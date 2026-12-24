require "rails_helper"

# Rack::Attack limits (the test cache is a null store, so they are switched on here with a memory store): 429 with
# Retry-After and the usual error body; Portal lookups have their own, larger limit; sign-in is also limited per email.
RSpec.describe "Rate limits" do
  around do |ex|
    old = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    ex.run
  ensure
    Rack::Attack.cache.store = old
  end

  before { travel_to Time.zone.local(2026, 11, 3, 9, 0, 18) }

  def sign_in(email, ip: "10.0.0.1")
    post api_v1_portal_session_path, params: { email:, password: "Wrong123!" }, as: :json, headers: { "REMOTE_ADDR" => ip }
  end

  it "answers 429 with Retry-After and the usual error object" do
    5.times { sign_in("priya@google.com") }
    expect(response).to have_http_status(:unauthorized)
    sign_in("priya@google.com")
    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"]).to eq("42")
    expect(json[:error]).to eq(code: "too_many_requests", message: "Too many tries. Try again in 42 seconds", details: { retry_after: 42 }, fields: [])
  end

  it "limits sign-in per email from any IP, and per IP across emails" do
    5.times { |i| sign_in("priya@google.com", ip: "10.0.1.#{i}") }
    sign_in("priya@google.com", ip: "10.0.2.1")
    expect(response).to have_http_status(:too_many_requests)

    10.times { |i| sign_in("user#{i}@google.com", ip: "10.0.3.1") }
    expect(response).to have_http_status(:unauthorized)
    sign_in("other@google.com", ip: "10.0.3.1")
    expect(response).to have_http_status(:too_many_requests)
  end

  it "keeps lookups apart from sign-in, so mistyped emails don't lock the password step" do
    12.times { post lookup_api_v1_portal_session_path, params: { email: "nobody@x.sg" }, as: :json }
    expect(response).to have_http_status(:unprocessable_content)
    sign_in("priya@google.com")
    expect(response).to have_http_status(:unauthorized)

    19.times { post lookup_api_v1_portal_session_path, params: { email: "nobody@x.sg" }, as: :json }
    expect(response).to have_http_status(:too_many_requests)
  end

  it "limits Driver app Change Password and boarding pass scans per driver, not per IP" do
    company = create(:company)
    within_tenant(company) { %w[+6591234567 +6598765432].each { create(:driver, phone: it) } }
    token = driver_token("91234567")
    other = driver_token("98765432")

    change = ->(t) { patch api_v1_driver_app_password_path, params: { current_password: "wrong", password: "New-pass1" }, headers: as(t), as: :json }
    10.times { change.(token) }
    expect(response).to have_http_status(:unprocessable_content)
    change.(token)
    expect(response).to have_http_status(:too_many_requests)
    change.(other) # same IP, another driver
    expect(response).to have_http_status(:unprocessable_content)

    61.times { post "/api/v1/driver/runs/1/scan", params: { text: "x" }, headers: as(token), as: :json }
    expect(response).to have_http_status(:too_many_requests)
    post "/api/v1/driver/runs/1/scan", params: { text: "x" }, headers: as(other), as: :json
    expect(response).not_to have_http_status(:too_many_requests)
  end

  it "limits the public tracking page per IP and per token (V6-D1)" do
    get_page = ->(token, ip) { get "/api/v1/public/tracking/#{token}", headers: { "REMOTE_ADDR" => ip } }
    30.times { get_page.("tok", "10.0.5.1") }
    expect(response).to have_http_status(:not_found)
    get_page.("other", "10.0.5.1")
    expect(response).to have_http_status(:too_many_requests)

    90.times { |i| get_page.("tok", "10.0.6.#{i % 4}") } # 120 for the token now
    get_page.("tok", "10.0.7.1")
    expect(response).to have_http_status(:too_many_requests)
    get_page.("fresh", "10.0.7.1")
    expect(response).to have_http_status(:not_found)
  end
end
