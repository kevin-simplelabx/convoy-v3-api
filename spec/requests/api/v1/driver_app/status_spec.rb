require "rails_helper"

# Convoy Driver app › the status message (V6-B1, POST /driver/status): shift, why location may be missing, the phone's
# permissions. One row per account, an older message never overwrites a newer one, any message counts as "alive".
RSpec.describe "Driver app status" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:kumar) { within_tenant(company) { create(:driver, name: "Kumar", phone: "+6591234567") } }
  let(:account) { DriverAccount.find_by!(phone: "+6591234567") }
  let(:token) { driver_token("91234567") }
  let(:perm) { { loc: "precise", always: true, batt: true, notif: true } }

  before { travel_to Time.zone.local(2026, 12, 21, 9, 0) }

  def report(body, tok = token)
    post api_v1_driver_app_status_path, params: body, headers: as(tok), as: :json
  end

  it "stores the latest message and answers with the server's shift" do
    report({ shift: true, loc: "ok", perm:, at: Time.current.iso8601 })
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to eq(recorded: true, shift: true)
    expect(account.reload.app_status).to have_attributes(shift: true, loc: "ok", perm_location: "precise", perm_always: true, perm_battery: true,
                                                         perm_notifications: true, reported_at: Time.current, received_at: Time.current,
                                                         loc_since: Time.current)
  end

  it "keeps loc_since while loc stays the same and moves it when loc changes" do
    report({ shift: true, loc: "perm", perm: perm.merge(loc: "off"), at: Time.current.iso8601 })
    first = Time.current
    travel 2.minutes
    report({ shift: true, loc: "perm", perm: perm.merge(loc: "off"), at: Time.current.iso8601 })
    expect(account.reload.app_status).to have_attributes(loc: "perm", perm_location: "off", loc_since: first, reported_at: Time.current)

    travel 2.minutes
    report({ shift: true, loc: "bg", perm: perm.merge(always: false), at: Time.current.iso8601 })
    expect(account.reload.app_status).to have_attributes(loc: "bg", perm_always: false, loc_since: Time.current)
    expect(DriverAppStatus.count).to eq(1)
  end

  it "ignores an older message but still counts it as alive" do
    report({ shift: true, loc: "ok", perm:, at: Time.current.iso8601 })
    travel 3.minutes
    report({ shift: false, loc: "svc", perm:, at: (Time.current - 10.minutes).iso8601 })
    expect(json[:data]).to include(recorded: false)
    expect(account.reload.app_status).to have_attributes(shift: true, loc: "ok", received_at: Time.current)
  end

  it "does not change the shift (PUT /driver/shift does) and refreshes the session's last_seen_at" do
    report({ shift: false, loc: "ok", perm:, at: Time.current.iso8601 })
    expect(json[:data]).to include(shift: true) # the server's shift, nothing logged
    expect(account.shifts.count).to eq(0)
    session_id = DriverJwt.find_by!(driver_account: account).driver_app_session_id
    expect(session_id).to be_present
    seen = ActsAsTenant.without_tenant { DriverAppSession.find(session_id).last_seen_at }
    expect(seen).to be_within(1.second).of(Time.current)
  end

  it "takes approx as approximate, a future time as now and missing perm flags as on" do
    report({ shift: true, loc: "ok", perm: { loc: "approx" }, at: 1.hour.from_now.iso8601 })
    expect(account.reload.app_status).to have_attributes(perm_location: "approximate", perm_always: true, perm_battery: true, reported_at: Time.current)
  end

  it "refuses a missing shift, an unknown loc, a bad perm.loc and a bad time with 422" do
    [ { loc: "ok" }, { shift: true, loc: "nope" }, { shift: true, loc: "ok", perm: { loc: "maybe" } }, { shift: true, loc: "ok", at: "yesterday" } ].each do |body|
      report(body)
      expect(response).to have_http_status(:unprocessable_content), body.inspect
    end
    expect(DriverAppStatus.count).to eq(0)
  end

  it "needs a Driver app token" do
    report({ shift: true, loc: "ok" }, "nope")
    expect(response).to have_http_status(:unauthorized)
  end
end
