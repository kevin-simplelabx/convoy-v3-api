require "rails_helper"

# V9-A1 / R6: the Driver app's and the Convoy App's own Time Format: saved on the account, 12-hour by default, and used on
# lines already in the bell / inbox and on the push, whatever the company picked.
RSpec.describe "Time Format of the reader" do
  include ActiveJob::TestHelper

  before { travel_to Time.zone.local(2026, 11, 3, 6, 0) }

  let(:company) { create(:company, name: "SimpleDrive", time_format: "24") }

  it "is saved on the driver account and changes the old bell lines and the push" do
    kumar = within_tenant(company) { create(:driver, name: "Kumar", phone: "+6591234567") }
    token = driver_token("91234567")
    put api_v1_driver_app_device_path, params: { device: { platform: "ios", push_token: "fcm-kumar" } }, headers: as(token), as: :json
    tell = lambda do
      within_tenant(company) do
        DriverNotification.create!(company:, driver: kumar, kind: "run_changed", text_key: "run_new_time", params: { trip: "MBC", day: "today", at: 450 })
      end
    end
    bell = lambda do
      get api_v1_driver_app_notifications_path, headers: as(token)
      json[:data].find { it[:kind] == "run_changed" }[:body]
    end

    perform_enqueued_jobs { tell.call }
    expect(bell.call).to eq("MBC on today, 7:30 AM now starts at 7:30 AM.")

    patch api_v1_driver_app_account_path, params: { account: { time_format: "24" } }, headers: as(token), as: :json
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to include(phone: "+6591234567", time_format: "24")
    expect(bell.call).to eq("MBC on today, 07:30 now starts at 07:30.")
    perform_enqueued_jobs { tell.call }
    expect(fake_push.sent.pluck(:body)).to eq([ "MBC on today, 7:30 AM now starts at 7:30 AM.", "MBC on today, 07:30 now starts at 07:30." ])

    patch api_v1_driver_app_account_path, params: { account: { time_format: "am" } }, headers: as(token), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :fields).pluck(:field)).to eq([ "time_format" ])
  end

  it "is saved on the Convoy App account and changes the old alerts and the push" do
    account, token = app_user(mobile: "9188 2045")
    put api_v1_convoy_app_device_path, params: { device: { platform: "ios", push_token: "fcm-rachel" } }, headers: app_as(token), as: :json
    tell = lambda do |key|
      ConvoyApp::Alerts.write([ { app_account_id: account.id, company_id: company.id, kind: "shuttle_restored", text_key: "shuttle_restored",
                                  params: { trip: "MBC", at: 1050, day: "today" }, dedupe_key: key } ])
    end
    inbox = lambda do
      get api_v1_convoy_app_alerts_path, headers: app_as(token)
      json[:data].pluck(:body).uniq
    end

    perform_enqueued_jobs { tell.call("a") }
    expect(inbox.call).to eq([ "The 5:30 PM MBC shuttle today is back on." ])

    get api_v1_convoy_app_profile_path, headers: app_as(token)
    expect(json.dig(:data, :time_format)).to eq("12")
    patch api_v1_convoy_app_profile_path, params: { profile: { time_format: "24" } }, headers: app_as(token), as: :json
    expect(json.dig(:data, :time_format)).to eq("24")
    expect(inbox.call).to eq([ "The 17:30 MBC shuttle today is back on." ])
    perform_enqueued_jobs { tell.call("b") }
    expect(fake_push.sent.pluck(:body)).to eq([ "The 5:30 PM MBC shuttle today is back on.", "The 17:30 MBC shuttle today is back on." ])
  end
end
