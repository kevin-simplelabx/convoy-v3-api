require "rails_helper"

# Convoy Driver app › connection requests (A12) and Company Profile (A13): an invite is a bell line the driver sees with
# no company picked (Important while waiting, Recent once answered), lasts 48 hours then expires, and the profile shows
# the company's public details with the driver's metrics.
RSpec.describe "Driver app connection requests" do
  let(:company) { create(:company, name: "Island Coaches", ops_email: "ops@island.sg", ops_phone: "+6567770123", website: "https://island.sg") }
  let(:admin) { create(:user, :admin, company:, name: "Kevin Wang") }
  let!(:member) { within_tenant(company) { create(:driver, name: "Eric", phone: "+6592104100", status: :pending, invited_at: Time.current).tap { Drivers::Invite.call(driver: it, user: admin, company:) } } }
  let(:token) { driver_token("9210 4100") }

  def bell
    get api_v1_driver_app_notifications_path, headers: as(token)
    json
  end

  it "puts the request and a Welcome on the bell of a driver with no company, Important first" do
    data = bell[:data]
    request = data.find { it[:kind] == "connection_request" }
    expect(data.map { it[:kind] }).to include("welcome")
    expect(request).to include(important: true, read: false, body: "Kevin Wang from Island Coaches wants to connect with you as a driver.")
    expect(request[:request]).to include(key: "driver-#{member.id}", state: "pending", requested_by: "Kevin Wang", company: include(name: "Island Coaches", verified: false))
    expect(Time.zone.parse(request[:request][:expires_at]) - Time.zone.parse(request[:request][:sent_at])).to eq(48.hours)
    expect(bell[:meta]).to include(important: 1)
  end

  it "pushes a new request to the driver's phone, but not the Welcome" do
    put api_v1_driver_app_device_path, params: { device: { platform: "android", push_token: "fcm-eric" } }, headers: as(token), as: :json
    perform_enqueued_jobs do
      within_tenant(company) { Drivers::Act.call(driver: member.reload, action: "resend", user: admin, company:) }
    end
    expect(fake_push.sent.size).to eq(1)
    expect(fake_push.sent.first).to include(token: "fcm-eric", title: "Connection request")
    expect(fake_push.sent.first[:data]).to include(kind: "connection_request", membership: "driver-#{member.id}", company_id: company.id.to_s)
  end

  it "moves the line to Recent when accepted or declined, and tells the company" do
    post accept_api_v1_driver_app_company_path(key: "driver-#{member.id}"), headers: as(token)
    line = bell[:data].find { it[:kind] == "connection_request" }
    expect(line).to include(important: false, read: true)
    expect(line[:body]).to start_with("You accepted. You are now connected as a driver for Island Coaches.")
    expect(line[:request][:state]).to eq("accepted")

    other = within_tenant(company) { create(:driver, name: "Tom", phone: "+6598887766", status: :pending).tap { Drivers::Invite.call(driver: it, user: admin, company:) } }
    within_tenant(company) { other.update_columns(driver_account_id: member.reload.driver_account_id) }
    post decline_api_v1_driver_app_company_path(key: "driver-#{other.id}"), headers: as(token)
    expect(bell[:data].find { it[:request]&.dig(:key) == "driver-#{other.id}" }).to include(body: "You declined this request.", important: false)
    within_tenant(company) { expect(other.reload).to have_attributes(status: "declined", expired_at: nil) }
  end

  it "declines a request after 48 hours; the company sees Expired and the driver cannot answer" do
    token
    travel_to 47.hours.from_now do
      expect(DriverApp::ConnectionRequests.expire_due!).to eq(0)
    end
    travel_to 49.hours.from_now do
      expect(ConnectionRequestsExpireJob.perform_now).to eq(1)
      line = bell[:data].find { it[:kind] == "connection_request" }
      expect(line).to include(important: false, body: "This request was automatically declined after 48 hours without response.")
      expect(line[:request][:state]).to eq("expired")
      post accept_api_v1_driver_app_company_path(key: "driver-#{member.id}"), headers: as(token)
      expect(response).to have_http_status(:not_found)

      sign_in_as(admin)
      get api_v1_drivers_path, params: { status: "declined" }
      expect(json[:data].find { it[:id] == member.id }).to include(status: "declined", expired: true, requested_by: "Kevin Wang")
    end
  end

  it "refuses an answer past the 48 hours before the job has run" do
    travel_to 49.hours.from_now do
      post accept_api_v1_driver_app_company_path(key: "driver-#{member.id}"), headers: as(token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("has expired")
      expect(within_tenant(company) { member.reload.status }).to eq("declined")
    end
  end

  it "starts 48 hours again on a resend" do
    travel_to 30.hours.from_now do
      within_tenant(company) { Drivers::Act.call(driver: member.reload, action: "resend", user: admin, company:) }
      expect(member.reload.expires_at).to be_within(1.second).of(48.hours.from_now)
      expect(DriverNotification.unscoped.where(driver_id: member.id, kind: "connection_request").count).to eq(1)
    end
  end

  describe "Company Profile" do
    it "shows the public details and no metrics before the driver connects" do
      get api_v1_driver_app_company_profile_path(key: "driver-#{member.id}"), headers: as(token)
      expect(json[:data]).to include(key: "driver-#{member.id}", status: "pending", connected: false, metrics: nil)
      expect(json[:data][:company]).to include(name: "Island Coaches", initial: "I", logo: nil, verified: false, email: "ops@island.sg", website: "https://island.sg")
      expect(json[:data][:company][:phone]).to eq("+65 6777 0123")
    end

    it "shows Verified once Convoy Admin sets it, and the driver's metrics with that company only" do
      company.update!(verified: true)
      within_tenant(company) { member.reload.accept! }
      get api_v1_driver_app_company_profile_path(key: "driver-#{member.id}"), headers: as(token)
      expect(json[:data]).to include(connected: true, ended_on: nil)
      expect(json[:data][:company][:verified]).to be(true)
      expect(json[:data][:metrics]).to eq(from: member.reload.joined_at.to_date.to_s, to: nil, total_trips: 0, hours_driven: 0.0, distance_km: 0.0, avg_rating: nil)
    end

    it "gives Ended on for a company the driver left, and 404 for someone else's record" do
      token # signed in while the record was live: it links to the account then
      within_tenant(company) { member.reload.accept!; member.remove! }
      get api_v1_driver_app_company_profile_path(key: "driver-#{member.id}"), headers: as(token)
        expect(json[:data]).to include(status: "past", connected: false, ended_on: Date.current.to_s)
      stranger = within_tenant(company) { create(:driver, phone: "+6598887777", status: :pending) }
      get api_v1_driver_app_company_profile_path(key: "driver-#{stranger.id}"), headers: as(token)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "lets Convoy Admin set Verified on a company, nobody else" do
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_company_path(company), params: { company: { verified: true } }, as: :json
    expect(json[:data]).to include(verified: true)
    expect(company.reload.verified_at).to be_present
    patch api_v1_company_path(company), params: { company: { verified: false } }, as: :json
    expect(company.reload.verified_at).to be_nil

    sign_in_as(admin)
    patch api_v1_company_path(company), params: { company: { verified: true, website: "https://new.island.sg" } }, as: :json
    expect(company.reload).to have_attributes(verified_at: nil, website: "https://new.island.sg")
  end
end
