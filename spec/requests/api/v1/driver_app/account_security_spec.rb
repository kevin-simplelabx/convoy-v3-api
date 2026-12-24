require "rails_helper"

# Convoy Driver app account security (V2 24/11, tasks A7, A9, A11): new-device email code, Forgot Password by email
# code, Change Password, password rules, Logged-in Devices, biometric log-in (device key + signed challenge).
RSpec.describe "Driver app account security" do
  include ActiveJob::TestHelper

  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:driver) { within_tenant(company) { create(:driver, name: "Ahmad", phone: "+6591234567") } }
  let(:phone) { "+65 9123 4567" }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DRIVER_SHOW_CODE").and_return("1")
  end

  def device(id) = { device_id: id, device_name: id.titleize, platform: "android", country: "SG" }

  def code_sign_in(device_id)
    post code_api_v1_driver_app_session_path, params: { phone:, country: "SG" }, as: :json
    post api_v1_driver_app_session_path, params: { phone:, code: "123456", **device(device_id) }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def password_sign_in(device_id, password: "Driver123!")
    post email_api_v1_driver_app_session_path, params: { email: "ahmad@mail.com", password:, **device(device_id) }, as: :json
    json[:data]
  end

  def account = DriverAccount.find_by!(phone: "+6591234567")

  # An account with a verified email and password, signed in on "home-phone".
  def verified_account!
    token = code_sign_in("home-phone")[:token]
    account.update!(email: "ahmad@mail.com", email_verified_at: Time.current, password: "Driver123!", password_set_at: Time.current)
    token
  end

  def alive?(token)
    get api_v1_driver_app_session_path, headers: as(token)
    response.status == 200
  end

  describe "new device" do
    it "asks for an email code after the mobile code or the password on a phone the account has not used" do
      home = verified_account!

      step = code_sign_in("new-phone")
      expect(step).to include(next: "new_device", email_masked: "a***d@mail.com", expires_in: 1800, dev_code: match(/\A\d{6}\z/))
      expect(step).not_to have_key(:token)
      expect(enqueued_jobs.count { it["arguments"].first == "DriverMailer" }).to eq(1)

      post new_device_api_v1_driver_app_session_path, params: { pending_token: step[:pending_token], code: "000000" }, as: :json
      expect(json.dig(:error, :message)).to eq("That code is not right. Check the code in your email and enter it again")
      post new_device_code_api_v1_driver_app_session_path, params: { pending_token: step[:pending_token] }, as: :json
      new_code = json.dig(:data, :dev_code)
      post new_device_api_v1_driver_app_session_path, params: { pending_token: step[:pending_token], code: step[:dev_code] }, as: :json
      expect(json.dig(:error, :details, :code)).to eq([ "is not right" ]) # the resend replaced it
      post new_device_api_v1_driver_app_session_path, params: { pending_token: step[:pending_token], code: new_code }, as: :json
      expect(json[:data]).to include(token_type: "Bearer", this_phone: { biometric: false, sign_in_method: "code" })
      expect(alive?(home)).to be(true)

      # The phone is known now; the password on it signs in at once.
      expect(password_sign_in("new-phone")).to include(:token)
      expect(password_sign_in("third-phone")).to include(next: "new_device")
      expect(password_sign_in("third-phone", password: "wrong")).to be_nil
      expect(response).to have_http_status(:unauthorized)
    end

    it "does not ask without a verified email, nor for a brand new account; a pending step dies with a new password" do
      code_sign_in("home-phone")
      expect(code_sign_in("other-phone")).to include(:token)

      account.update!(email: "ahmad@mail.com", password: "Driver123!", password_set_at: Time.current)
      expect(code_sign_in("unverified-phone")).to include(:token)

      account.update!(email_verified_at: Time.current)
      step = code_sign_in("new-phone")
      account.update!(password: "Changed123!", password_set_at: Time.current)
      post new_device_api_v1_driver_app_session_path, params: { pending_token: step[:pending_token], code: step[:dev_code] }, as: :json
      expect(json[:error]).to include(code: "sign_in_expired", message: "This sign-in has expired. Log in again")
    end

    it "emails the code from Convoy, and on staging only to MAIL_ONLY_TO domains" do
      verified_account!
      allow(ENV).to receive(:[]).with("MAIL_ONLY_TO").and_return("simplelabx.io")
      perform_enqueued_jobs { code_sign_in("new-phone") }
      expect(ActionMailer::Base.deliveries).to be_empty

      allow(ENV).to receive(:[]).with("MAIL_ONLY_TO").and_return(nil)
      step = perform_enqueued_jobs { code_sign_in("new-phone") }
      mail = ActionMailer::Base.deliveries.last
      expect(mail).to have_attributes(to: [ "ahmad@mail.com" ], subject: "#{step[:dev_code]} is your Convoy Driver code")
      expect(mail[:from].display_names).to eq([ "Convoy" ])
      expect(mail.text_part.body.to_s).to include("logging in on a new phone", step[:dev_code], "30 minutes")
    end
  end

  describe "Forgot Password" do
    it "resets with an emailed code, logs every phone out and ends biometric log-in; unknown emails get the same answer" do
      home = verified_account!
      other = password_sign_in("home-phone")[:token]
      account.phones.update_all(biometric_public_key: "key", biometric_enabled_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

      post code_api_v1_driver_app_password_path, params: { email: "nobody@mail.com" }, as: :json
      expect(json[:data]).to eq(email: "nobody@mail.com", expires_in: 1800)
      post verify_api_v1_driver_app_password_path, params: { email: "nobody@mail.com", code: "123456" }, as: :json
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")

      post code_api_v1_driver_app_password_path, params: { email: " Ahmad@Mail.com" }, as: :json
      code = json.dig(:data, :dev_code)
      post verify_api_v1_driver_app_password_path, params: { email: "ahmad@mail.com", code: }, as: :json
      reset_token = json.dig(:data, :reset_token)
      expect(reset_token).to be_present

      post reset_api_v1_driver_app_password_path, params: { reset_token:, password: "weakpassword" }, as: :json
      expect(json.dig(:error, :details, :password)).to eq([ "Make the password stronger: it needs an upper case letter, a number, and a special character" ])
      post reset_api_v1_driver_app_password_path, params: { reset_token:, password: "New-pass1", password_confirmation: "New-pass1" }, as: :json
      expect(json[:data]).to eq(email: "ahmad@mail.com")
      expect([ alive?(home), alive?(other) ]).to eq([ false, false ])
      expect(account.phones.with_biometric).to be_empty

      post reset_api_v1_driver_app_password_path, params: { reset_token:, password: "Again-pass2" }, as: :json
      expect(json[:error]).to include(code: "reset_expired")
      expect(password_sign_in("home-phone", password: "New-pass1")).to include(:token)
    end

    it "verifies an unverified email" do
      code_sign_in("home-phone")
      account.update!(email: "ahmad@mail.com", password: "Driver123!", password_set_at: Time.current)
      post code_api_v1_driver_app_password_path, params: { email: "ahmad@mail.com" }, as: :json
      post verify_api_v1_driver_app_password_path, params: { email: "ahmad@mail.com", code: json.dig(:data, :dev_code) }, as: :json
      post reset_api_v1_driver_app_password_path, params: { reset_token: json.dig(:data, :reset_token), password: "New-pass1" }, as: :json
      expect(account.email_verified?).to be(true)
    end
  end

  describe "Change Password and Logged-in Devices" do
    it "lists the phones, logs the others out, and a password change logs them out too" do
      travel_to Time.zone.local(2026, 11, 30, 9)
      first = code_sign_in("old-phone")[:token]
      travel 1.hour
      second = code_sign_in("work-phone")[:token]
      travel 1.hour
      mine = code_sign_in("my-phone")[:token]

      get api_v1_driver_app_sessions_path, headers: as(mine)
      expect(json[:data].map { it.slice(:name, :this_phone, :platform, :country, :sign_in_method) }).to eq(
        [ { name: "My Phone", this_phone: true, platform: "android", country: "SG", sign_in_method: "code" },
          { name: "Work Phone", this_phone: false, platform: "android", country: "SG", sign_in_method: "code" },
          { name: "Old Phone", this_phone: false, platform: "android", country: "SG", sign_in_method: "code" } ]
      )
      expect(json[:data].last).to include(signed_in_at: "2026-11-30T09:00:00.000+08:00", last_active_at: "2026-11-30T09:00:00.000+08:00")

      delete api_v1_driver_app_other_sessions_path, headers: as(mine)
      expect(json[:data]).to eq(signed_out: 2)
      expect([ alive?(first), alive?(second), alive?(mine) ]).to eq([ false, false, true ])

      patch api_v1_driver_app_password_path, params: { current_password: "x", password: "New-pass1" }, headers: as(mine), as: :json
      expect(json.dig(:error, :message)).to eq("Add an email and a password to your account first, then you can change the password here")
      account.update!(email: "ahmad@mail.com", password: "Driver123!", password_set_at: Time.current)
      again = code_sign_in("old-phone")[:token]
      patch api_v1_driver_app_password_path, params: { current_password: "wrong", password: "New-pass1" }, headers: as(mine), as: :json
      expect(json.dig(:error, :message)).to eq("Your current password is not right. Check it and enter it again")
      patch api_v1_driver_app_password_path, params: { current_password: "Driver123!", password: "New-pass1", password_confirmation: "Other-1!" },
                                             headers: as(mine), as: :json
      expect(json.dig(:error, :details, :password_confirmation)).to be_present
      patch api_v1_driver_app_password_path, params: { current_password: "Driver123!", password: "New-pass1" }, headers: as(mine), as: :json
      expect(json[:data]).to eq(signed_out: 1)
      expect([ alive?(again), alive?(mine) ]).to eq([ false, true ])
    end
  end

  describe "biometric log-in" do
    let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
    let(:public_key) { Base64.strict_encode64(key.public_to_der) }

    def biometric_sign_in(device_id, signer: key)
      post challenge_api_v1_driver_app_session_path, params: { device_id: }, as: :json
      challenge = json.dig(:data, :challenge)
      return json unless challenge

      post biometric_api_v1_driver_app_session_path,
           params: { challenge:, signature: Base64.strict_encode64(signer.sign("SHA256", challenge)), **device(device_id) }, as: :json
      json
    end

    it "turns on right after a sign-in, logs in with a signed challenge, and keeps the key when another phone signs in" do
      token = code_sign_in("my-phone")[:token]
      put api_v1_driver_app_biometric_path, params: { public_key: "not a key" }, headers: as(token), as: :json
      expect(json.dig(:error, :details, :public_key)).to eq([ "is not an EC P-256 public key" ])
      put api_v1_driver_app_biometric_path, params: { public_key: }, headers: as(token), as: :json
      expect(json[:data]).to include(biometric: true)

      delete api_v1_driver_app_session_path, headers: as(token)
      code_sign_in("other-phone")
      expect(biometric_sign_in("other-phone").dig(:error, :code)).to eq("biometric_off")

      signed_in = biometric_sign_in("my-phone")[:data]
      expect(signed_in).to include(token_type: "Bearer", this_phone: { biometric: true, sign_in_method: "biometric" })

      expect(biometric_sign_in("my-phone", signer: OpenSSL::PKey::EC.generate("prime256v1")).dig(:error, :code)).to eq("biometric_failed")
      post challenge_api_v1_driver_app_session_path, params: { device_id: "my-phone" }, as: :json
      challenge = json.dig(:data, :challenge)
      signature = Base64.strict_encode64(key.sign("SHA256", challenge))
      post biometric_api_v1_driver_app_session_path, params: { challenge:, signature:, **device("my-phone") }, as: :json
      expect(response).to have_http_status(:ok)
      post biometric_api_v1_driver_app_session_path, params: { challenge:, signature:, **device("my-phone") }, as: :json
      expect(json.dig(:error, :code)).to eq("biometric_failed")

      travel 3.minutes
      post challenge_api_v1_driver_app_session_path, params: { device_id: "my-phone" }, as: :json
      challenge = json.dig(:data, :challenge)
      travel 3.minutes
      post biometric_api_v1_driver_app_session_path,
           params: { challenge:, signature: Base64.strict_encode64(key.sign("SHA256", challenge)), **device("my-phone") }, as: :json
      expect(json.dig(:error, :code)).to eq("biometric_failed")

      delete api_v1_driver_app_biometric_path, headers: as(signed_in[:token])
      expect(biometric_sign_in("my-phone").dig(:error, :code)).to eq("biometric_off")
    end

    it "needs Confirm it's you later, and a biometric sign-in is never fresh" do
      token = code_sign_in("my-phone")[:token]
      travel 11.minutes
      put api_v1_driver_app_biometric_path, params: { public_key: }, headers: as(token), as: :json
      expect(json[:error]).to include(code: "confirm_needed", message: "Confirm it's you first. Enter the code we sent to your phone")

      post code_api_v1_driver_app_biometric_path, headers: as(token)
      expect(json[:data]).to eq(phone_display: "+65 9123 4567", expires_in: 1800)
      put api_v1_driver_app_biometric_path, params: { public_key:, code: "000000" }, headers: as(token), as: :json
      expect(json.dig(:error, :message)).to eq("That code is not right. Check the code in your SMS and enter it again")
      put api_v1_driver_app_biometric_path, params: { public_key:, code: "123456" }, headers: as(token), as: :json
      expect(json[:data]).to include(biometric: true)

      bio = biometric_sign_in("my-phone").dig(:data, :token)
      put api_v1_driver_app_biometric_path, params: { public_key: }, headers: as(bio), as: :json
      expect(json.dig(:error, :code)).to eq("confirm_needed")
    end

    it "ends on Log Out of All Other Devices for the other phones, and one account per phone" do
      phone_a = code_sign_in("phone-a")[:token]
      put api_v1_driver_app_biometric_path, params: { public_key: }, headers: as(phone_a), as: :json
      mine = code_sign_in("phone-b")[:token]
      put api_v1_driver_app_biometric_path, params: { public_key: Base64.strict_encode64(OpenSSL::PKey::EC.generate("prime256v1").public_to_der) },
                                            headers: as(mine), as: :json
      delete api_v1_driver_app_other_sessions_path, headers: as(mine)
      expect(account.phones.with_biometric.map(&:device_digest)).to eq([ DriverPhone.digest("phone-b") ])

      # Another driver turns it on for the same phone: the first account's key on it ends.
      within_tenant(company) { create(:driver, phone: "+6598765432") }
      post code_api_v1_driver_app_session_path, params: { phone: "+6598765432", country: "SG" }, as: :json
      post api_v1_driver_app_session_path, params: { phone: "+6598765432", code: "123456", **device("phone-b") }, as: :json
      put api_v1_driver_app_biometric_path, params: { public_key: }, headers: as(json.dig(:data, :token)), as: :json
      expect(account.phones.with_biometric).to be_empty
      expect(biometric_sign_in("phone-b").dig(:data, :account, :phone)).to eq("+6598765432")
    end
  end
end
