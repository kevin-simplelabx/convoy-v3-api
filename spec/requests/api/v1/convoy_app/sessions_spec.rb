require "rails_helper"

# Convoy App Log In (Mobile code, Email password, Work code) and Create Account (contact → code → Your Name → Secure Your
# Account). Log In never creates an account except on the Work tab; the account check comes before any code or password.
# Codes are always 123456 for now. Several phones may be signed in.
RSpec.describe "Convoy App log in and create account" do
  let(:phone) { app_phone }

  def ask_code(**target) = post(code_api_v1_convoy_app_session_path, params: target, as: :json)
  def log_in(mobile, code: "123456") = post(api_v1_convoy_app_session_path, params: { mobile:, code:, **phone }, as: :json)
  def email_log_in(email, password) = post(email_api_v1_convoy_app_session_path, params: { email:, password:, **phone }, as: :json)
  def sign_up_code(**target) = post(code_api_v1_convoy_app_signup_path, params: target, as: :json)
  def sign_up(code: "123456", **target) = post(api_v1_convoy_app_signup_path, params: { **target, code:, **phone }, as: :json)

  describe "Log In, Mobile tab" do
    let!(:account) { create(:app_account, mobile: "+6591882045") }

    it "checks the account before any code, then logs in by code" do
      ask_code(mobile: "9166 0001")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json[:error]).to include(code: "no_account", message: "No account with +65 9166 0001 yet. Check for a typo, or create an account with it")
      expect(AppSignInCode.count).to eq(0)

      ask_code(mobile: "9188 2045")
      expect(json[:data]).to eq(kind: "mobile", value: "+6591882045", display: "+65 9188 2045", expires_in: 600)
      log_in("+65 9188 2045")
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(token_type: "Bearer", token: be_present, expires_at: be_present)
      expect(json.dig(:data, :account)).to include(id: account.id, profile_complete: true,
                                                   login: { password_set: false, personal_mobile: true, personal_email: false, work_only: false },
                                                   this_phone: { biometric: false, sign_in_method: "code" })
      expect(AppAccount.count).to eq(1)
      expect(account.reload.last_sign_in_at).to be_present
      expect(account.phones.sole).to have_attributes(name: "Pixel 8", platform: "android", device_digest: AppPhone.digest("spec-phone"))
    end

    it "refuses a bad mobile, no mobile, an email, and a log-in without a device id" do
      ask_code(mobile: "1234 5678")
      expect(json.dig(:error, :message)).to eq("Enter an 8-digit Singapore mobile number")
      ask_code(email: "rachel@gmail.com")
      expect(response).to have_http_status(:bad_request)

      ask_code(mobile: "9188 2045")
      post api_v1_convoy_app_session_path, params: { mobile: "9188 2045", code: "123456" }, as: :json
      expect(json[:error]).to include(message: "This phone has no device id. Update the app and try again", details: { device_id: [ "can't be blank" ] })
      post api_v1_convoy_app_session_path, params: { mobile: "9188 2045", code: "123456", **phone, platform: "nokia" }, as: :json
      expect(json.dig(:error, :details)).to eq(platform: [ "is not ios or android" ])
    end

    it "needs a code that was asked for, and that is right, and that is used once" do
      log_in("9188 2045")
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
      ask_code(mobile: "9188 2045")
      log_in("9188 2045", code: "000000")
      expect(json[:error]).to include(message: "That code is not right. Check the code you were sent and enter it again", details: { code: [ "is not right" ] })
      log_in("9188 2045")
      expect(response).to have_http_status(:ok)
      log_in("9188 2045")
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
    end

    it "expires the code after 5 wrong tries, even for the right code, and after 10 minutes" do
      ask_code(mobile: "9188 2045")
      5.times { log_in("9188 2045", code: "111111") }
      log_in("9188 2045")
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
      ask_code(mobile: "9188 2045")
      travel 11.minutes
      log_in("9188 2045")
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
    end

    it "cancels Delete Account" do
      account.update!(delete_requested_at: 3.days.ago)
      app_token(mobile: "9188 2045")
      expect(json.dig(:data, :account, :delete_requested_at)).to be_nil
    end
  end

  describe "a mobile of another country (V7-G4)" do
    it "creates an account, logs in however the number is typed, and refuses a half number" do
      sign_up_code(mobile: "+60 12 345 6789")
      expect(json.dig(:data, :value)).to eq("+60123456789")
      sign_up(mobile: "+60 12 345 6789")
      expect(response).to be_successful, json.inspect

      ask_code(mobile: "+6012-345 6789")
      expect(json.dig(:data, :display)).to eq("+60 12-345 6789")

      ask_code(mobile: "+60 12")
      expect(json.dig(:error, :message)).to eq("Enter the full mobile number with its country code")
    end
  end

  describe "Log In, Email tab" do
    let!(:account) { create(:app_account, mobile: "+6591882045", email: "rachel@gmail.com") }

    it "answers no_account, work_email, no_password and wrong_password, then logs in with the password" do
      email_log_in("nobody@gmail.com", "Convoy123")
      expect(json[:error]).to include(code: "no_account", message: "No account with nobody@gmail.com yet. Check for a typo, or create an account with it")
      create(:app_identity, :work, value: "rachel@google.com")
      email_log_in("rachel@google.com", "Convoy123")
      expect(json[:error]).to include(code: "work_email", message: "This is a work email. Use the Work tab to log in")
      email_log_in("rachel@gmail.com", "Convoy123")
      expect(json[:error]).to include(code: "no_password", message: "No password set yet. Log in with your mobile number")

      account.update!(password: "Convoy123", password_set_at: Time.current)
      email_log_in("rachel@gmail.com", "Convoy124")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json[:error]).to include(code: "wrong_password", message: "Wrong password. Try again or tap Forgot Password")
      email_log_in(" Rachel@Gmail.com ", "Convoy123")
      expect(json.dig(:data, :next)).to eq("new_device") # a phone this account has not used, and it has a mobile
      app_finish_new_device
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :account)).to include(id: account.id, this_phone: { biometric: false, sign_in_method: "password" })
    end

    it "tells an email-only account with no password to use Forgot Password" do
      create(:app_account, email: "solo@gmail.com")
      email_log_in("solo@gmail.com", "Convoy123")
      expect(json.dig(:error, :message)).to eq("No password set yet. Tap Forgot Password to set one")
    end
  end

  describe "Log In, Work tab" do
    it "refuses a personal email, then logs in by code or creates the account" do
      post work_code_api_v1_convoy_app_session_path, params: { email: "rachel@gmail.com" }, as: :json
      expect(json[:error]).to include(code: "personal_email",
                                      message: "This looks like a personal email. Log in with the Email tab, or enter your work email.")
      create(:app_account, email: "rachel@simpledrive.sg") # own domain saved as personal (Create Account, R2)
      post work_code_api_v1_convoy_app_session_path, params: { email: "rachel@simpledrive.sg" }, as: :json
      expect(json.dig(:error, :code)).to eq("personal_email")

      post work_code_api_v1_convoy_app_session_path, params: { email: "Priya@Google.com" }, as: :json
      expect(json[:data]).to eq(kind: "email", value: "priya@google.com", display: "priya@google.com", expires_in: 600)
      post work_api_v1_convoy_app_session_path, params: { email: "priya@google.com", code: "123456", **phone }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      account = AppAccount.find(json.dig(:data, :account, :id))
      expect(json.dig(:data, :account)).to include(profile_complete: false,
                                                   login: { password_set: false, personal_mobile: false, personal_email: false, work_only: true })
      expect(account.identities.map { [ it.tag, it.value ] }).to eq([ %w[work priya@google.com] ])

      app_token(email: "priya@google.com", device_id: "other-phone")
      expect(json.dig(:data, :account, :id)).to eq(account.id) # work-only: no new-phone code
      expect(AppAccount.count).to eq(2)
    end
  end

  describe "Create Account" do
    it "by mobile: contact → code → Your Name (profile_required until then) → Later skips the email and password" do
      create(:app_account, mobile: "+6591773301")
      sign_up_code(mobile: "9177 3301")
      expect(json[:error]).to include(code: "account_exists", message: "There is already an account with +65 9177 3301. Log in instead")

      sign_up_code(mobile: "9188 2045")
      expect(json[:data]).to eq(kind: "mobile", value: "+6591882045", display: "+65 9188 2045", expires_in: 600)
      sign_up(mobile: "9188 2045", code: "000000")
      expect(json.dig(:error, :message)).to eq("That code is not right. Check the code you were sent and enter it again")
      sign_up(mobile: "9188 2045")
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :account)).to include(profile_complete: false, needs_identity: false, display_name: nil)
      expect(json.dig(:data, :account, :identities).map { it.slice(:kind, :tag, :value) }).to eq([ { kind: "mobile", tag: "personal", value: "+6591882045" } ])
      token = json.dig(:data, :token)

      post api_v1_convoy_app_company_suggestions_path, params: { identity_id: 1, company_name: "X" }, headers: app_as(token), as: :json
      expect(json[:error]).to include(code: "profile_required", message: "Create your account first")
      patch api_v1_convoy_app_profile_path, params: { profile: { first_name: "Rachel", last_name: "Tan" } }, headers: app_as(token), as: :json
      expect(json.dig(:error, :details)).to eq(accept_terms: [ "must be accepted" ])
      patch api_v1_convoy_app_profile_path, params: { profile: { first_name: " Rachel ", last_name: "Tan", name_order: "last", accept_terms: true } },
                                            headers: app_as(token), as: :json
      expect(json[:data]).to include(display_name: "Tan Rachel", profile_complete: true,
                                     login: { password_set: false, personal_mobile: true, personal_email: false, work_only: false },
                                     this_phone: { biometric: false, sign_in_method: "code" })

      # step 4: the personal email with its password, verified by code (Later = skip both)
      app_add_identity(token, kind: "email", value: "rachel@gmail.com", password: "Rachel2026", password_confirmation: "Rachel2026")
      expect(json.dig(:data, :login)).to include(password_set: true, personal_email: true)
      email_log_in("rachel@gmail.com", "Rachel2026") # the same phone: known, no second code
      expect(json.dig(:data, :token)).to be_present
    end

    it "by email: a company-domain Personal Email stays personal, the password is set, the mobile can wait" do
      sign_up_code(email: "Rachel@SimpleDrive.sg")
      sign_up(email: "rachel@simpledrive.sg")
      token = json.dig(:data, :token)
      expect(json.dig(:data, :account, :identities).map { it.slice(:tag, :value) }).to eq([ { tag: "personal", value: "rachel@simpledrive.sg" } ])
      patch api_v1_convoy_app_profile_path, params: { profile: { first_name: "Rachel", last_name: "Tan", accept_terms: true } }, headers: app_as(token), as: :json

      put api_v1_convoy_app_password_path, params: { password: "rachel2026", password_confirmation: "rachel2026" }, headers: app_as(token), as: :json
      expect(json[:data]).to eq(password_set: true, signed_out: 0)
      get api_v1_convoy_app_session_path, headers: app_as(token)
      expect(json.dig(:data, :account, :login)).to eq(password_set: true, personal_mobile: false, personal_email: true, work_only: false)
      email_log_in("rachel@simpledrive.sg", "rachel2026")
      expect(response).to have_http_status(:ok)
    end

    it "carries on with an account that never finished Your Name" do
      unfinished = create(:app_account, :unfinished, mobile: "+6591882045")
      sign_up_code(mobile: "9188 2045")
      sign_up(mobile: "9188 2045")
      expect(json.dig(:data, :account, :id)).to eq(unfinished.id)
    end
  end

  it "keeps a person signed in on several phones, and signing out ends only that phone" do
    create(:app_account, mobile: "+6591882045")
    phone_one = app_token(mobile: "9188 2045", device: "Pixel 8", device_id: "one")
    phone_two = app_token(mobile: "9188 2045", device: "iPhone", device_id: "two")
    expect(AppJwt.order(:id).map(&:name)).to eq([ "Pixel 8", "iPhone" ])
    expect(AppPhone.count).to eq(2)

    delete api_v1_convoy_app_session_path, headers: app_as(phone_one)
    expect(response).to have_http_status(:no_content)
    get api_v1_convoy_app_session_path, headers: app_as(phone_one)
    expect(response).to have_http_status(:unauthorized)
    get api_v1_convoy_app_session_path, headers: app_as(phone_two)
    expect(response).to have_http_status(:ok)
  end

  it "refuses no token, a made-up token and an expired sign-in" do
    get api_v1_convoy_app_session_path
    expect(response).to have_http_status(:unauthorized)
    get api_v1_convoy_app_session_path, headers: app_as("nope")
    expect(response).to have_http_status(:unauthorized)

    token = app_token(mobile: "9188 2045")
    AppJwt.update_all(exp: 1.minute.ago)
    get api_v1_convoy_app_session_path, headers: app_as(token)
    expect(response).to have_http_status(:unauthorized)
  end

  it "keeps a code for one purpose from working for another" do
    _account, token = app_user
    post code_api_v1_convoy_app_identities_path, params: { kind: "mobile", value: "9177 3301" }, headers: app_as(token), as: :json
    create(:app_account, mobile: "+6591773301")
    log_in("9177 3301")
    expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
    sign_up(mobile: "9166 0001")
    expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
  end
end
