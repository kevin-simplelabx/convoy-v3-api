require "rails_helper"

# Convoy App log-in security (V2 28/11/2026, A2–A3): the new-phone code to the other personal contact, Face ID per phone
# (signed challenge), Forgot Password (code → new password → logged in, other phones out), Set / Change Password.
RSpec.describe "Convoy App log-in security" do
  let!(:account) { create(:app_account, mobile: "+6591882045", email: "rachel@gmail.com", password: "Convoy123", password_set_at: 1.day.ago) }
  let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
  let(:public_key) { Base64.strict_encode64(key.public_to_der) }

  def phone(id) = app_phone(device_id: id)
  def sign(challenge) = Base64.strict_encode64(key.sign("SHA256", challenge))

  def face_id_log_in(device_id, signature: nil)
    post challenge_api_v1_convoy_app_session_path, params: { device_id: }, as: :json
    challenge = json.dig(:data, :challenge)
    post biometric_api_v1_convoy_app_session_path, params: { challenge:, signature: signature || sign(challenge), **phone(device_id) }, as: :json
  end

  describe "new phone" do
    it "sends a second code to the other personal contact, masked, then signs in; the phone is known after" do
      app_token(mobile: "9188 2045", device_id: "first") # an account's first phone is new too
      post code_api_v1_convoy_app_session_path, params: { mobile: "9188 2045" }, as: :json
      post api_v1_convoy_app_session_path, params: { mobile: "9188 2045", code: "123456", **phone("second") }, as: :json
      expect(json[:data]).to include(next: "new_device", sent_to: { kind: "email", display: "r***l@gmail.com" }, expires_in: 600)
      expect(json[:data]).not_to have_key(:token)
      pending_token = json.dig(:data, :pending_token)

      post new_device_code_api_v1_convoy_app_session_path, params: { pending_token: }, as: :json
      expect(json.dig(:data, :next)).to eq("new_device")
      post new_device_api_v1_convoy_app_session_path, params: { pending_token:, code: "000000" }, as: :json
      expect(json.dig(:error, :message)).to eq("That code is not right. Check the code you were sent and enter it again")
      post new_device_api_v1_convoy_app_session_path, params: { pending_token:, code: "123456" }, as: :json
      expect(json.dig(:data, :account, :id)).to eq(account.id)
      expect(account.phones.count).to eq(2)

      post email_api_v1_convoy_app_session_path, params: { email: "rachel@gmail.com", password: "Convoy123", **phone("second") }, as: :json
      expect(json.dig(:data, :token)).to be_present
      post email_api_v1_convoy_app_session_path, params: { email: "rachel@gmail.com", password: "Convoy123", **phone("third") }, as: :json
      expect(json.dig(:data, :sent_to)).to eq(kind: "mobile", display: "+65 **** 2045")
    end

    it "asks nothing of an account with one contact, and voids a pending token once the password changes" do
      solo = create(:app_account, mobile: "+6591773301")
      app_token(mobile: "9177 3301", device_id: "x")
      expect(json.dig(:data, :account, :id)).to eq(solo.id)

      post email_api_v1_convoy_app_session_path, params: { email: "rachel@gmail.com", password: "Convoy123", **phone("new") }, as: :json
      pending_token = json.dig(:data, :pending_token)
      account.update!(password: "Changed123")
      post new_device_api_v1_convoy_app_session_path, params: { pending_token:, code: "123456" }, as: :json
      expect(json[:error]).to include(code: "sign_in_expired", message: "This log-in has expired. Log in again")
    end

    it "uses the mobile, else the personal email, for a work email on a new phone" do
      create(:app_identity, :work, app_account: account, value: "rachel@google.com")
      post work_code_api_v1_convoy_app_session_path, params: { email: "rachel@google.com" }, as: :json
      post work_api_v1_convoy_app_session_path, params: { email: "rachel@google.com", code: "123456", **phone("w") }, as: :json
      expect(json.dig(:data, :sent_to)).to eq(kind: "mobile", display: "+65 **** 2045")
    end
  end

  describe "Face ID" do
    it "turns on right after a log-in, logs in by signature on that phone, and survives Sign Out" do
      token = app_token(mobile: "9188 2045", device_id: "pixel")
      put api_v1_convoy_app_biometric_path, params: { public_key: "nope" }, headers: app_as(token), as: :json
      expect(json.dig(:error, :details)).to eq(public_key: [ "is not an EC P-256 public key" ])
      put api_v1_convoy_app_biometric_path, params: { public_key: }, headers: app_as(token), as: :json
      expect(json[:data]).to include(biometric: true, enabled_at: be_present)
      get api_v1_convoy_app_profile_path, headers: app_as(token)
      expect(json.dig(:data, :this_phone)).to eq(biometric: true, sign_in_method: "code")

      delete api_v1_convoy_app_session_path, headers: app_as(token)
      face_id_log_in("pixel", signature: Base64.strict_encode64("bad"))
      expect(json[:error]).to include(code: "biometric_failed")
      face_id_log_in("pixel")
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :account)).to include(id: account.id, this_phone: { biometric: true, sign_in_method: "biometric" })
      by_face = json.dig(:data, :token)

      post challenge_api_v1_convoy_app_session_path, params: { device_id: "other" }, as: :json
      expect(json[:error]).to include(code: "biometric_off")

      delete api_v1_convoy_app_biometric_path, headers: app_as(by_face)
      expect(response).to have_http_status(:no_content)
      post challenge_api_v1_convoy_app_session_path, params: { device_id: "pixel" }, as: :json
      expect(json.dig(:error, :code)).to eq("biometric_off")
    end

    it "asks the password or a code when turned on later (R6)" do
      token = app_token(mobile: "9188 2045", device_id: "pixel")
      travel 11.minutes
      put api_v1_convoy_app_biometric_path, params: { public_key: }, headers: app_as(token), as: :json
      expect(json[:error]).to include(code: "confirm_needed")
      put api_v1_convoy_app_biometric_path, params: { public_key:, password: "Wrong1234" }, headers: app_as(token), as: :json
      expect(json[:error]).to include(code: "wrong_password")
      post code_api_v1_convoy_app_biometric_path, headers: app_as(token), as: :json
      expect(json[:data]).to eq(sent_to: { kind: "mobile", display: "+65 9188 2045" }, expires_in: 600)
      put api_v1_convoy_app_biometric_path, params: { public_key:, code: "123456" }, headers: app_as(token), as: :json
      expect(json.dig(:data, :biometric)).to be(true)
      put api_v1_convoy_app_biometric_path, params: { public_key:, password: "Convoy123" }, headers: app_as(token), as: :json
      expect(json.dig(:data, :biometric)).to be(true)
    end
  end

  describe "Forgot Password" do
    it "refuses an unknown or work email, then code → reset token → new password → logged in here, out everywhere else" do
      post code_api_v1_convoy_app_password_path, params: { email: "nobody@gmail.com" }, as: :json
      expect(json[:error]).to include(code: "no_account", message: "There is no account with nobody@gmail.com. Check for a typo")
      create(:app_identity, :work, app_account: account, value: "rachel@google.com")
      post code_api_v1_convoy_app_password_path, params: { email: "rachel@google.com" }, as: :json
      expect(json[:error]).to include(code: "work_email", message: "This is a work email. Use the Work tab to log in")

      other = app_token(mobile: "9188 2045", device_id: "old-phone")
      account.phones.sole.biometric_on!(public_key)

      post code_api_v1_convoy_app_password_path, params: { email: "Rachel@gmail.com" }, as: :json
      expect(json[:data]).to eq(kind: "email", value: "rachel@gmail.com", display: "rachel@gmail.com", expires_in: 600)
      post verify_api_v1_convoy_app_password_path, params: { email: "rachel@gmail.com", code: "123456" }, as: :json
      reset_token = json.dig(:data, :reset_token)
      expect(json.dig(:data, :expires_in)).to eq(900)

      post reset_api_v1_convoy_app_password_path, params: { reset_token:, password: "short", **phone("new-phone") }, as: :json
      expect(json[:error]).to include(message: "Set a password that meets every rule")
      post reset_api_v1_convoy_app_password_path, params: { reset_token:, password: "NewPass123", password_confirmation: "NewPass123",
                                                            **phone("new-phone") }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :token)).to be_present # no new-phone code (R5)
      expect(account.reload.valid_password?("NewPass123")).to be(true)
      get api_v1_convoy_app_session_path, headers: app_as(other)
      expect(response).to have_http_status(:unauthorized)
      expect(AppPhone.with_biometric.count).to eq(0)

      post reset_api_v1_convoy_app_password_path, params: { reset_token:, password: "Again1234", **phone("new-phone") }, as: :json
      expect(json[:error]).to include(code: "reset_expired")
    end

    it "sets a first password for an account that had none (R1)" do
      account.update_columns(encrypted_password: "", password_set_at: nil)
      post code_api_v1_convoy_app_password_path, params: { email: "rachel@gmail.com" }, as: :json
      post verify_api_v1_convoy_app_password_path, params: { email: "rachel@gmail.com", code: "123456" }, as: :json
      post reset_api_v1_convoy_app_password_path, params: { reset_token: json.dig(:data, :reset_token), password: "First1234", **phone("p") }, as: :json
      expect(json.dig(:data, :account, :login, :password_set)).to be(true)
    end
  end

  describe "Set / Change Password" do
    it "changes with the current password and signs the other phones out (and their Face ID)" do
      here = app_token(mobile: "9188 2045", device_id: "here")
      there = app_token(mobile: "9188 2045", device_id: "there")
      account.phones.find_each { it.biometric_on!(public_key) }

      put api_v1_convoy_app_password_path, params: { password: "NewPass123" }, headers: app_as(here), as: :json
      expect(json[:error]).to include(code: "wrong_password", message: "Current password is wrong. Check it and try again")
      put api_v1_convoy_app_password_path, params: { current_password: "Convoy123", password: "nonumber" }, headers: app_as(here), as: :json
      expect(json[:error]).to include(message: "Set a password that meets every rule", details: { password: [ "needs a number" ] })
      put api_v1_convoy_app_password_path, params: { current_password: "Convoy123", password: "NewPass123" }, headers: app_as(here), as: :json
      expect(json[:data]).to eq(password_set: true, signed_out: 1)

      get api_v1_convoy_app_session_path, headers: app_as(there)
      expect(response).to have_http_status(:unauthorized)
      get api_v1_convoy_app_session_path, headers: app_as(here)
      expect(json.dig(:data, :account, :this_phone, :biometric)).to be(true)
      expect(AppPhone.with_biometric.count).to eq(1)
    end

    it "sets one only with a personal email" do
      _david, token = app_user(mobile: "9177 3301", name: %w[David Tan])
      put api_v1_convoy_app_password_path, params: { password: "David1234" }, headers: app_as(token), as: :json
      expect(json[:error]).to include(code: "email_needed", message: "Add a personal email first, then set a password")
    end
  end

  it "Delete Account turns Face ID off on every phone" do
    token = app_token(mobile: "9188 2045", device_id: "pixel")
    account.phones.sole.biometric_on!(public_key)
    delete api_v1_convoy_app_profile_path, headers: app_as(token)
    expect(AppPhone.with_biometric.count).to eq(0)
  end
end
