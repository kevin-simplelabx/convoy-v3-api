require "rails_helper"

# Convoy Driver app (V2 24/11, tasks A8, A10, B11, R12, R13): change mobile number (email code → new number → code to the
# new number), Delete Account (30-day grace, cancelled by signing in, purge job), licence capture and the profile checklist.
RSpec.describe "Driver app account lifecycle" do
  include ActiveJob::TestHelper

  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:driver) { within_tenant(company) { create(:driver, name: "Ahmad", phone: "+6591234567") } }
  let(:phone) { "+65 9123 4567" }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DRIVER_SHOW_CODE").and_return("1")
  end

  def device(id) = { device_id: id, device_name: id.titleize, platform: "android", country: "SG" }

  def code_sign_in(device_id = "home-phone", number: phone)
    post code_api_v1_driver_app_session_path, params: { phone: number, country: "SG" }, as: :json
    post api_v1_driver_app_session_path, params: { phone: number, code: "123456", **device(device_id) }, as: :json
    json[:data]
  end

  def account = DriverAccount.find_by!(phone: @phone || "+6591234567")

  def signed_in!(email: true)
    token = code_sign_in[:token]
    account.update!(email: "ahmad@mail.com", email_verified_at: Time.current, password: "Driver123!", password_set_at: Time.current) if email
    token
  end

  def alive?(token)
    get api_v1_driver_app_session_path, headers: as(token)
    response.status == 200
  end

  describe "change mobile number (A8)" do
    it "needs a verified email first" do
      token = signed_in!(email: false)
      post code_api_v1_driver_app_mobile_path, headers: as(token)
      expect(json[:error]).to include(code: "email_needed", message: "Add your email first. A mobile number can only be changed with a verified email")

      account.update!(email: "ahmad@mail.com")
      post code_api_v1_driver_app_mobile_path, headers: as(token)
      expect(json[:error]).to include(code: "email_unverified")
    end

    it "checks the email code, then the code sent to the new number, and the companies see the new number" do
      token = signed_in!(email: false)
      other = code_sign_in("tablet")[:token]
      account.update!(email: "ahmad@mail.com", email_verified_at: Time.current)
      account_id = account.id

      post code_api_v1_driver_app_mobile_path, headers: as(token)
      expect(json[:data]).to include(email_masked: "a***d@mail.com", expires_in: 1800)
      email_code = json.dig(:data, :dev_code)

      post number_api_v1_driver_app_mobile_path, params: { code: email_code, phone: "+65 9123 4567" }, headers: as(token), as: :json
      expect(json.dig(:error, :details, :phone)).to eq([ "is the same as now" ])
      post number_api_v1_driver_app_mobile_path, params: { code: email_code, phone: "91234999" }, headers: as(token), as: :json
      expect(json.dig(:error, :details, :phone)).to eq([ "is not a valid mobile number" ]) # no "+"
      post number_api_v1_driver_app_mobile_path, params: { code: "000000", phone: "+65 9123 4999" }, headers: as(token), as: :json
      expect(json.dig(:error, :details, :code)).to eq([ "is not right" ])

      post number_api_v1_driver_app_mobile_path, params: { code: email_code, phone: "+65 9123 4999" }, headers: as(token), as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(phone: "+6591234999", phone_display: "+65 9123 4999", expires_in: 1800)
      change = json.dig(:data, :change_token)
      expect(DriverAccount.find(account_id).phone).to eq("+6591234567")

      patch api_v1_driver_app_mobile_path, params: { change_token: change, code: "000000" }, headers: as(token), as: :json
      expect(json.dig(:error, :details, :code)).to eq([ "is not right" ])
      patch api_v1_driver_app_mobile_path, params: { change_token: "junk", code: "123456" }, headers: as(token), as: :json
      expect(json[:error]).to include(code: "change_expired")
      patch api_v1_driver_app_mobile_path, params: { change_token: change, code: "123456" }, headers: as(token), as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to eq(phone: "+6591234999", phone_display: "+65 9123 4999")

      expect(DriverAccount.find_by!(phone: "+6591234999").id).to eq(account_id)
      expect(within_tenant(company) { driver.reload.phone }).to eq("+6591234999")
      expect(within_tenant(company) { driver.reload.driver_account_id }).to eq(account_id)
      expect(alive?(token)).to be(true)
      expect(alive?(other)).to be(true) # other devices stay signed in

      patch api_v1_driver_app_mobile_path, params: { change_token: change, code: "123456" }, headers: as(token), as: :json
      expect(json[:error]).to include(code: "change_expired") # works once
    end

    it "refuses a number another account or another driver of a company already has" do
      token = signed_in!
      DriverAccount.create!(phone: "+6598887777")
      post code_api_v1_driver_app_mobile_path, headers: as(token)
      email_code = json.dig(:data, :dev_code)

      post number_api_v1_driver_app_mobile_path, params: { code: email_code, phone: "+65 9888 7777" }, headers: as(token), as: :json
      expect(json[:error][:message]).to eq("+65 9888 7777 is already used for another Driver account. Enter a different number")

      within_tenant(company) { create(:driver, name: "Bala", phone: "+6597776666") }
      post number_api_v1_driver_app_mobile_path, params: { code: email_code, phone: "+65 9777 6666" }, headers: as(token), as: :json
      expect(json[:error][:message]).to eq("SimpleDrive already has another driver with that number. Ask them to change it first")
    end
  end

  describe "delete account (A10)" do
    it "disconnects from every company, signs out everywhere and cancels when the driver logs in again" do
      token = signed_in!(email: false)
      tablet = code_sign_in("tablet")[:token]
      account.update!(email: "ahmad@mail.com", email_verified_at: Time.current)

      post code_api_v1_driver_app_account_path, headers: as(token)
      expect(json[:data]).to include(phone_display: "+65 9123 4567", expires_in: 1800)
      delete api_v1_driver_app_account_path, params: { code: "000000" }, headers: as(token), as: :json
      expect(json.dig(:error, :details, :code)).to eq([ "is not right" ])

      freeze_time do
        delete api_v1_driver_app_account_path, params: { code: "123456" }, headers: as(token), as: :json
        expect(response).to have_http_status(:ok), json.inspect
        expect(json[:data]).to include(delete_on: 30.days.from_now.to_date.iso8601)
      end
      expect(alive?(token)).to be(false)
      expect(alive?(tablet)).to be(false)
      expect(account.phones).to be_empty
      expect(within_tenant(company) { driver.reload.status }).to eq("past")

      # logging in within 30 days cancels it, with a notice; the company has to invite again
      step = code_sign_in("home-phone") # the phones were forgotten, so the email code is asked for too
      expect(step).to include(next: "new_device")
      post new_device_api_v1_driver_app_session_path, params: { pending_token: step[:pending_token], code: step[:dev_code] }, as: :json
      session = json[:data]
      expect(session[:notice]).to eq(kind: "deletion_cancelled", message: "Deletion cancelled")
      expect(account.reload.deletion_requested_at).to be_nil
      expect(session[:memberships].pluck(:status)).to eq([ "past" ])
      get api_v1_driver_app_session_path, headers: as(session[:token])
      expect(json[:data]).not_to have_key(:notice)
    end

    it "removes the profile, licences and photos 30 days later and keeps the company's records" do
      token = signed_in!
      post capture_api_v1_driver_app_licences_path, params: capture_params("dl"), headers: as(token)
      account.update!(name: "Ahmad", photo: fixture_file_upload("photo.png", "image/png"))
      post code_api_v1_driver_app_account_path, headers: as(token)
      delete api_v1_driver_app_account_path, params: { code: "123456" }, headers: as(token), as: :json
      id = account.id

      travel_to 29.days.from_now do
        DriverAccountsPurgeJob.perform_now
        expect(DriverAccount.exists?(id)).to be(true)
      end
      travel_to 31.days.from_now do
        expect { DriverAccountsPurgeJob.perform_now }.to change(DriverAccount, :count).by(-1)
      end
      expect(DriverLicence.where(driver_account_id: id)).to be_empty
      expect(Audited::Audit.where(auditable_type: "DriverAccount", auditable_id: id)).to be_empty
      expect(Audited::Audit.where(associated_type: "DriverAccount", associated_id: id)).to be_empty
      kept = within_tenant(company) { driver.reload }
      expect(kept).to have_attributes(name: "Ahmad", driver_account_id: nil, status: "past")

      # the number can start again from scratch: no old history comes back
      fresh = code_sign_in("home-phone")
      expect(fresh[:memberships]).to eq([])
      expect(fresh[:account]).to include(name: nil, email: nil)
      expect(fresh).not_to have_key(:notice)
    end
  end

  def capture_params(kind, **extra)
    { licence: { kind:, card_version: "physical", expires_on: "2031-05-01", card_front: fixture_file_upload("photo.png", "image/png"),
                 card_back: fixture_file_upload("photo.png", "image/png"), **extra } }
  end

  describe "licence capture and the checklist (B11, R12)" do
    it "captures a physical card, a Singpass screenshot, and counts the licence done without classes" do
      token = signed_in!
      get api_v1_driver_app_profile_path, headers: as(token)
      expect(json.dig(:data, :completeness, :items).pluck(:key)).to eq(
        %w[phone personal_details email_password driving_licence vocational_licence photo address]
      )
      expect(json.dig(:data, :completeness, :items).select { it[:required] }.pluck(:key)).to eq([ "personal_details" ])

      post capture_api_v1_driver_app_licences_path, params: { licence: { kind: "dl", card_version: "physical", card_front: fixture_file_upload("photo.png", "image/png") } }, headers: as(token)
      expect(json.dig(:error, :details)).to include(card_back: [ "can't be blank" ])

      post capture_api_v1_driver_app_licences_path, params: capture_params("dl", expires_on: ""), headers: as(token)
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(kind: "dl", card_version: "physical", captured: true, expires_on: nil, expiry_status: "missing",
                                     card_front: hash_including(:url), card_back: hash_including(:url))
      post capture_api_v1_driver_app_licences_path, params: capture_params("vl", expires_on: ""), headers: as(token)
      expect(json.dig(:error, :details, :expires_on)).to eq([ "can't be blank" ])
      post capture_api_v1_driver_app_licences_path, params: capture_params("vl"), headers: as(token)
      expect(json[:data]).to include(kind: "vl", expires_on: "2031-05-01", captured: true)
      post capture_api_v1_driver_app_licences_path, params: capture_params("other"), headers: as(token)
      expect(response).to have_http_status(:unprocessable_content)

      get api_v1_driver_app_profile_path, headers: as(token)
      done = json.dig(:data, :completeness, :items).select { it[:done] }.pluck(:key)
      expect(done).to include("driving_licence", "vocational_licence")

      # a Singpass digital card: one screenshot, no back
      post capture_api_v1_driver_app_licences_path, headers: as(token),
                                                    params: { licence: { kind: "dl", card_version: "digital", card_front: fixture_file_upload("photo.png", "image/png"),
                                                                         card_back: fixture_file_upload("photo.png", "image/png") } }
      expect(json[:data]).to include(card_version: "digital", captured: true, card_back: nil, expires_on: nil)
      expect(DriverLicence.where(kind: "dl").count).to eq(1) # replaced, not added

      # the companies get the list
      expect(ActsAsTenant.with_tenant(company) { driver.reload.kyc_profile.licences.pluck("kind") }).to eq(%w[dl vl])
    end

    it "offers the Singpass digital card in Singapore only" do
      token = signed_in!
      account.update!(country: "MY")
      post capture_api_v1_driver_app_licences_path, headers: as(token),
                                                    params: { licence: { kind: "dl", card_version: "digital", card_front: fixture_file_upload("photo.png", "image/png") } }
      expect(json.dig(:error, :details, :card_version)).to eq([ "is only for Singapore" ])
    end

    it "offers Citizen / Permanent Resident / Work Pass / Other and labels a Work Pass holder's number FIN" do
      token = signed_in!
      patch api_v1_driver_app_profile_path, params: { profile: { residential_status: "Singapore Citizen" } }, headers: as(token), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch api_v1_driver_app_profile_path, params: { profile: { residential_status: "Work Pass" } }, headers: as(token), as: :json
      expect(json[:data]).to include(residential_status: "Work Pass", id_label: "FIN")
      patch api_v1_driver_app_profile_path, params: { profile: { residential_status: "Citizen" } }, headers: as(token), as: :json
      expect(json[:data]).to include(id_label: "NRIC")
    end
  end
end
