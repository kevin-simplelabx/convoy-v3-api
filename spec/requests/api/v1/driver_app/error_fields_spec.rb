require "rails_helper"

# V8-B7 pass 7: the Driver app names the field to blame in `error.fields` ({ field, code, message }) so the phone can
# mark the input; the message is a whole sentence a driver can act on.
RSpec.describe "Driver app error fields" do
  let(:today) { Date.new(2026, 11, 3) }
  let(:company) { create(:company, name: "SimpleDrive") }

  before do
    within_tenant(company) { create(:driver, name: "Ahmad", phone: "+6591234567") }
    travel_to today.in_time_zone.change(hour: 10)
  end

  def signed_in = (integration_session.bearer_token = driver_token("91234567"))

  it "marks the mobile number and the region on sign-in" do
    post code_api_v1_driver_app_session_path, params: { phone: "9123 4567", country: "SG" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("phone", code: "invalid", message: /9123 4567 is not a valid mobile number/).first

    post code_api_v1_driver_app_session_path, params: { phone: "+65 9123 4567", country: "VN" }, as: :json
    expect(json).to have_error_field("country", code: "not_in_list", message: "Pick your region to continue").first
  end

  it "marks the profile field that failed, a Singpass lock and a wrong current password" do
    signed_in
    patch api_v1_driver_app_profile_path, params: { profile: { postal_code: "52031" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("postal_code", message: "Enter the postal code as 6 digits, like 238801").first

    DriverAccount.last.update!(singpass_verified_at: Time.current, singpass_fields: %w[name])
    patch api_v1_driver_app_profile_path, params: { profile: { name: "Someone Else" } }, as: :json
    expect(json).to have_error_field("name", code: "verified", message: "Full Name is verified with Singpass, so it cannot be changed here").first

    patch email_api_v1_driver_app_profile_path, params: { email: "ahmad@mail.com", password: "Driver123!" }, as: :json
    patch email_api_v1_driver_app_profile_path, params: { email: "ahmad@mail.com", password: "Other123!", current_password: "nope" }, as: :json
    expect(json).to have_error_field("current_password", code: "wrong_password").first
  end

  it "marks the licence photo and the expiry date of a capture" do
    signed_in
    post capture_api_v1_driver_app_licences_path, params: { kind: "vl", expires_on: "" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("card_front", code: "required", message: "Add a photo of the front of your licence")
    expect(json).to have_error_field("card_back", code: "required")

    post capture_api_v1_driver_app_licences_path, params: { kind: "dl", card_version: "scan" }, as: :json
    expect(json).to have_error_field("card_version", code: "not_in_list").first
  end

  it "marks the day range a driver asks for" do
    signed_in
    get api_v1_driver_app_runs_path, params: { from: "2026-13-45" }
    expect(json).to have_error_field("from", message: "2026-13-45 is not a date. Pick a day like 2026-11-03").first

    get api_v1_driver_app_runs_path, params: { from: "2026-11-10", to: "2026-11-01" }
    expect(json).to have_error_field("to").first

    put api_v1_driver_app_shift_path, params: { on: true, source: "robot" }, as: :json
    expect(json).to have_error_field("source", code: "not_in_list").first
  end
end
