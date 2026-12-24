require "rails_helper"

# Convoy App › Account › Mobile and Emails: add / change / re-verify / remove a mobile or email with a code, free-mail
# is never a work email, one personal per kind, one work email per domain, a mobile moves between accounts, an email never.
RSpec.describe "Convoy App identities" do
  let!(:rachel) { app_user(mobile: "9188 2045") }
  let(:account) { rachel[0] }
  let(:token) { rachel[1] }

  def values = AppAccount.find(account.id).identities.map { [ it.kind, it.tag, it.value ] }

  it "lists every identity with its use and, for a work email, its next check" do
    app_add_identity(token, kind: "email", value: "Rachel@Gmail.com")
    app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
    get api_v1_convoy_app_identities_path, headers: app_as(token)
    expect(response).to have_http_status(:ok)
    expect(json[:data].map { it.slice(:kind, :tag, :value, :display, :domain, :reverify_state, :uses) }).to eq(
      [ { kind: "email", tag: "personal", value: "rachel@gmail.com", display: "rachel@gmail.com", domain: "gmail.com", reverify_state: nil, uses: [] },
        { kind: "email", tag: "work", value: "rachel@google.com", display: "rachel@google.com", domain: "google.com", reverify_state: "ok", uses: [] },
        { kind: "mobile", tag: "personal", value: "+6591882045", display: "+65 9188 2045", domain: nil, reverify_state: nil, uses: [] } ]
    )
    expect(json.dig(:data, 1, :reverify_due_on)).to eq(12.months.from_now.to_date.iso8601)
  end

  describe "add" do
    it "adds a personal email and a work email, each with its code" do
      app_add_identity(token, kind: "email", value: "rachel@gmail.com")
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(outcome: "added", identity: hash_including(kind: "email", tag: "personal", value: "rachel@gmail.com"))
      expect(json.dig(:data, :identities).size).to eq(2)

      app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
      expect(json.dig(:data, :outcome)).to eq("added")
      app_add_identity(token, kind: "email", value: "rachel@dbs.com", tag: "work")
      expect(json.dig(:data, :outcome)).to eq("added")
      expect(values).to contain_exactly(%w[mobile personal +6591882045], %w[email personal rachel@gmail.com], %w[email work rachel@google.com], %w[email work rachel@dbs.com])
    end

    it "answers the code step with what to verify" do
      post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "Rachel@Google.com", tag: "work" }, headers: app_as(token), as: :json
      expect(json[:data]).to eq(kind: "email", value: "rachel@google.com", display: "rachel@google.com", tag: "work", replace: false, expires_in: 600)
    end

    it "never takes a personal mail provider as a work email" do
      app_add_identity(token, kind: "email", value: "rachel@gmail.com", tag: "work")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to start_with("Gmail, Outlook and other personal providers can't be a work email")
      expect(values).to eq([ %w[mobile personal +6591882045] ])
    end

    it "takes one work email per domain" do
      app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
      app_add_identity(token, kind: "email", value: "rachel.tan@google.com", tag: "work")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("You already have a work email at google.com. Remove it first to add another")
    end

    it "takes one personal email and one mobile, unless it is a change" do
      app_add_identity(token, kind: "email", value: "rachel@gmail.com")
      expect(json.dig(:data, :identity, :sign_in)).to be(true)
      app_add_identity(token, kind: "email", value: "rachel@outlook.com")
      expect(json.dig(:error, :message)).to eq("You can only have one personal email. Use Change Personal Email")
      app_add_identity(token, kind: "mobile", value: "9177 3301")
      expect(json.dig(:error, :message)).to eq("You can only have one mobile number. Use Change Mobile")
      app_add_identity(token, kind: "email", value: "rachel@gmail.com")
      expect(json.dig(:error, :message)).to eq("This is already on your account")
    end

    it "treats a mobile as personal whatever tag was sent and checks the format" do
      fresh = app_token(email: "new@google.com")
      app_add_identity(fresh, kind: "mobile", value: "9166 0001", tag: "work")
      expect(json.dig(:data, :identity)).to include(tag: "personal", value: "+6591660001")
      app_add_identity(token, kind: "mobile", value: "6123 4567", replace: true)
      expect(json.dig(:error, :message)).to eq("Enter an 8-digit Singapore mobile number")
      app_add_identity(token, kind: "email", value: "nope", tag: "personal")
      expect(json.dig(:error, :message)).to eq("Enter a valid email address, like name@example.com")
      app_add_identity(token, kind: "email", value: "x@y.com", tag: "boss")
      expect(json.dig(:error, :details)).to eq(tag: [ "is not valid" ])
    end

    it "needs the right code, and a code for this value" do
      add = { kind: "email", value: "rachel@gmail.com", password: app_password }
      post verify_api_v1_convoy_app_identities_path, params: add.merge(code: "123456"), headers: app_as(token), as: :json
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
      post code_api_v1_convoy_app_identities_path, params: add, headers: app_as(token), as: :json
      post verify_api_v1_convoy_app_identities_path, params: add.merge(code: "654321"), headers: app_as(token), as: :json
      expect(json.dig(:error, :message)).to eq("That code is not right. Check the code you were sent and enter it again")
      post verify_api_v1_convoy_app_identities_path, params: add.merge(value: "other@gmail.com", code: "123456"), headers: app_as(token), as: :json
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
      expect(values).to eq([ %w[mobile personal +6591882045] ])
    end

    it "works without a finished Create Your Account (the screens are reachable first)" do
      fresh = app_token(email: "new@google.com")
      get api_v1_convoy_app_identities_path, headers: app_as(fresh)
      expect(response).to have_http_status(:ok)
      app_add_identity(fresh, kind: "mobile", value: "9177 3301")
      expect(json.dig(:data, :outcome)).to eq("added")
    end

    it "keeps a code from working twice" do
      app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
      post verify_api_v1_convoy_app_identities_path, params: { kind: "email", value: "rachel@google.com", tag: "work", code: "123456" },
                                                     headers: app_as(token), as: :json
      expect(json.dig(:error, :message)).to eq("That code has expired. Ask for a new code")
    end
  end

  describe "change" do
    before { app_add_identity(token, kind: "email", value: "rachel@gmail.com") }

    it "replaces the personal email after Confirm it is you, and tells the old email" do
      app_add_identity(token, kind: "email", value: "rachel@outlook.com", replace: true)
      expect(json.dig(:error, :code)).to eq("confirm_needed")

      expect { app_change_identity(token, account, kind: "email", value: "rachel@outlook.com") }
        .to have_enqueued_mail(AppMailer, :email_changed).with("rachel@gmail.com", "rachel@outlook.com")
      expect(json[:data]).to include(outcome: "changed", told: "rachel@gmail.com")
      expect(values).to contain_exactly(%w[mobile personal +6591882045], %w[email personal rachel@outlook.com])
    end

    it "changes the mobile: no empty moment, the old number is told, the new one logs in" do
      allow(ConvoyApp::Sms).to receive(:deliver)
      app_change_identity(token, account, kind: "mobile", value: "9177 3301")
      expect(json[:data]).to include(outcome: "changed", told: "+65 9188 2045")
      expect(ConvoyApp::Sms).to have_received(:deliver).with("+6591882045", /now uses \+65 9177 3301/)
      expect(values).to contain_exactly(%w[mobile personal +6591773301], %w[email personal rachel@gmail.com])
      expect(AppIdentityMove.count).to eq(0)
      expect(app_token(mobile: "9177 3301")).to be_present
      expect(json.dig(:data, :account, :id)).to eq(account.id)
    end

    it "confirms with the password or Face ID too; a token is for that identity and dies with the change" do
      email = account.identities.find_by(kind: "email")
      mobile = account.identities.find_by(kind: "mobile")
      post confirm_api_v1_convoy_app_identities_path, params: { identity_id: mobile.id, password: "Wrong123" }, headers: app_as(token), as: :json
      expect(json.dig(:error, :code)).to eq("wrong_password")
      post confirm_api_v1_convoy_app_identities_path, params: { identity_id: mobile.id }, headers: app_as(token), as: :json
      expect(json.dig(:error, :code)).to eq("confirm_needed")
      post confirm_api_v1_convoy_app_identities_path, params: { identity_id: mobile.id, password: app_password }, headers: app_as(token), as: :json
      mobile_token = json.dig(:data, :confirm_token)
      expect(json.dig(:data, :expires_in)).to eq(600)

      app_add_identity(token, kind: "email", value: "rachel@outlook.com", replace: true, confirm_token: mobile_token)
      expect(json.dig(:error, :code)).to eq("confirm_needed") # confirmed the mobile, not the email
      app_add_identity(token, kind: "mobile", value: "9177 3301", replace: true, confirm_token: mobile_token)
      expect(json.dig(:data, :outcome)).to eq("changed")
      app_add_identity(token, kind: "mobile", value: "9166 0001", replace: true, confirm_token: mobile_token)
      expect(json.dig(:error, :code)).to eq("confirm_needed") # the number it confirmed has gone

      key = OpenSSL::PKey::EC.generate("prime256v1")
      account.jwts.last.app_phone.biometric_on!(Base64.strict_encode64(key.public_to_der))
      post challenge_api_v1_convoy_app_session_path, params: { device_id: "spec-phone" }, as: :json
      challenge = json.dig(:data, :challenge)
      post confirm_api_v1_convoy_app_identities_path, params: { identity_id: email.id, challenge:, signature: "bad" }, headers: app_as(token), as: :json
      expect(json.dig(:error, :code)).to eq("biometric_failed")
      post challenge_api_v1_convoy_app_session_path, params: { device_id: "spec-phone" }, as: :json
      challenge = json.dig(:data, :challenge)
      signature = Base64.strict_encode64(key.sign("SHA256", challenge))
      post confirm_api_v1_convoy_app_identities_path, params: { identity_id: email.id, challenge:, signature: }, headers: app_as(token), as: :json
      expect(json.dig(:data, :confirm_token)).to be_present
    end
  end

  it "asks for a personal email before Change Mobile, and the first personal email sets the password" do
    post code_api_v1_convoy_app_identities_path, params: { kind: "mobile", value: "9177 3301", replace: true }, headers: app_as(token), as: :json
    expect(json[:error]).to include(code: "email_needed",
                                    message: "Add a personal email first, so you can still log in while you change your number")

    post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "rachel@gmail.com" }, headers: app_as(token), as: :json
    expect(json.dig(:error, :message)).to eq("Enter a password")
    post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "rachel@gmail.com", password: "short1" }, headers: app_as(token), as: :json
    expect(json[:error]).to include(message: "Set a password that meets every rule", details: { password: [ "needs at least 8 characters" ] })
    post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "rachel@gmail.com", password: "longenough", password_confirmation: "other" },
                                                 headers: app_as(token), as: :json
    expect(json.dig(:error, :details)).to eq(password: [ "needs a number" ], password_confirmation: [ "doesn't match Password" ])

    app_add_identity(token, kind: "email", value: "rachel@gmail.com", password: "Rachel2026")
    expect(json.dig(:data, :login)).to eq(password_set: true, personal_mobile: true, personal_email: true, work_only: false)
    expect(account.reload.valid_password?("Rachel2026")).to be(true)
    # a work email never asks for one
    fresh = app_token(email: "new@google.com")
    app_add_identity(fresh, kind: "email", value: "new@dbs.com", tag: "work", password: nil)
    expect(json.dig(:data, :outcome)).to eq("added")
  end

  describe "a mobile of another account" do
    let!(:david) { create(:app_account, first_name: "David", mobile: "+6591773301", email: "david@gmail.com") }

    before { app_add_identity(token, kind: "email", value: "rachel@gmail.com") }

    it "moves to whoever verifies it, records the move and tells the old owner by email" do
      expect { app_change_identity(token, account, kind: "mobile", value: "9177 3301") }
        .to have_enqueued_mail(AppMailer, :identity_moved).with("david@gmail.com", "+65 9177 3301")
      expect(json[:data]).to include(outcome: "moved", identity: hash_including(value: "+6591773301"))
      expect(values).to contain_exactly(%w[mobile personal +6591773301], %w[email personal rachel@gmail.com])
      expect(david.reload.identities.map(&:value)).to eq([ "david@gmail.com" ])
      expect(AppIdentityMove.last).to have_attributes(kind: "mobile", value: "+6591773301", from_app_account_id: david.id, to_app_account_id: account.id,
                                                      moved_at: be_present)
    end

    it "leaves the old account with no identity when it was its only one: it stays signed in and is told to add one" do
      only = create(:app_account, first_name: "Only", mobile: "+6598765432")
      only_token = app_token(mobile: "9876 5432")
      app_change_identity(token, account, kind: "mobile", value: "9876 5432")
      expect(json.dig(:data, :outcome)).to eq("moved")
      expect(only.reload.identities).to be_empty

      get api_v1_convoy_app_session_path, headers: app_as(only_token)
      expect(response).to have_http_status(:ok)
      expect(json.dig(:data, :account)).to include(needs_identity: true, identities: [])
      get api_v1_convoy_app_profile_path, headers: app_as(only_token)
      expect(json.dig(:data, :needs_identity)).to be(true)
      app_add_identity(only_token, kind: "email", value: "only@gmail.com")
      expect(json.dig(:data, :outcome)).to eq("added")
      get api_v1_convoy_app_profile_path, headers: app_as(only_token)
      expect(json.dig(:data, :needs_identity)).to be(false)
    end

    it "signs the new owner in, not the old one, from then on" do
      app_change_identity(token, account, kind: "mobile", value: "9177 3301")
      app_token(mobile: "9177 3301")
      expect(json.dig(:data, :account, :id)).to eq(account.id)
    end
  end

  it "refuses an email that belongs to another account (accounts are never joined)" do
    create(:app_account, first_name: "Other", email: "shared@gmail.com")
    app_add_identity(token, kind: "email", value: "Shared@gmail.com")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to eq("This email is on another Convoy account. Sign in with it there instead")
    expect(values).to eq([ %w[mobile personal +6591882045] ])

    create(:app_account, first_name: "Boss", email: "boss@google.com")
    app_add_identity(token, kind: "email", value: "boss@google.com", tag: "work")
    expect(json.dig(:error, :message)).to eq("This email is on another Convoy account. Sign in with it there instead")
    expect(AppIdentityMove.count).to eq(0)
  end

  describe "re-verify a work email" do
    let!(:work) { create(:app_identity, :work, app_account: account, value: "rachel@google.com", verified_at: Time.current) }

    def state = AppIdentity.find(work.id).reverify_state

    it "is ok, due_soon 30 days before the 12-month mark, then paused" do
      get api_v1_convoy_app_identities_path, headers: app_as(token)
      row = json[:data].find { it[:id] == work.id }
      expect(row).to include(reverify_state: "ok", reverify_due_on: 12.months.from_now.to_date.iso8601)

      work.update!(verified_at: 12.months.ago + 29.days)
      expect(state).to eq("due_soon")
      get api_v1_convoy_app_identities_path, headers: app_as(token)
      expect(json[:data].find { it[:id] == work.id }[:reverify_state]).to eq("due_soon")

      work.update!(verified_at: 12.months.ago + 31.days)
      expect(state).to eq("ok")
      work.update!(verified_at: 12.months.ago - 1.day)
      get api_v1_convoy_app_identities_path, headers: app_as(token)
      expect(json[:data].find { it[:id] == work.id }[:reverify_state]).to eq("paused")
    end

    it "verifying again renews it without adding a row" do
      work.update!(verified_at: 13.months.ago)
      app_add_identity(token, kind: "email", value: "Rachel@Google.com", tag: "work")
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(outcome: "reverified", identity: hash_including(id: work.id, reverify_state: "ok"))
      expect(account.identities.count).to eq(2)
      expect(state).to eq("ok")
    end
  end

  describe "remove" do
    it "keeps the work email a Work-tab account was made with, even with another work email (R8, as the HTML)" do
      staff = app_token(email: "nicole.wong@google.com")
      app_add_identity(staff, kind: "email", value: "nicole.wong@mapletree.com.sg", tag: "work")
      expect(json.dig(:data, :identities).to_h { [ it[:value], it[:sign_in] ] })
        .to eq("nicole.wong@google.com" => true, "nicole.wong@mapletree.com.sg" => false)
      first, second = AppIdentity.where(value: %w[nicole.wong@google.com nicole.wong@mapletree.com.sg]).order(:id)
      delete api_v1_convoy_app_identity_path(first), headers: app_as(staff)
      expect(json.dig(:error, :message)).to eq("This is how you sign in. Add another one first, then switch to it")
      delete api_v1_convoy_app_identity_path(second), headers: app_as(staff)
      expect(response).to have_http_status(:ok), json.inspect
    end

    it "refuses a sign-in contact (the personal mobile and email, the last one left) and one in use" do
      delete api_v1_convoy_app_identity_path(account.identities.first), headers: app_as(token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("This is how you sign in. Add another one first, then switch to it")

      app_add_identity(token, kind: "email", value: "rachel@gmail.com")
      app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
      expect(json.dig(:data, :identities).to_h { [ it[:value], it[:sign_in] ] })
        .to eq("rachel@gmail.com" => true, "rachel@google.com" => false, "+6591882045" => true)
      account.identities.where(tag: "personal").find_each do |identity|
        delete api_v1_convoy_app_identity_path(identity), headers: app_as(token)
        expect(json.dig(:error, :message)).to eq("This is how you sign in. Add another one first, then switch to it")
      end

      work = account.identities.find_by(tag: "work")
      allow(ConvoyApp::Identities::Uses).to receive(:call).and_wrap_original do |m, **args|
        m.call(**args).merge(work.id => [ "Google shuttle" ])
      end
      delete api_v1_convoy_app_identity_path(work), headers: app_as(token)
      expect(json.dig(:error, :message)).to eq("This is used by Google shuttle. Add another one first, then switch to it")
      expect(account.identities.count).to eq(3)
    end

    it "removes a work email and answers the rest" do
      app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
      email = account.identities.find_by(kind: "email")
      delete api_v1_convoy_app_identity_path(email), headers: app_as(token)
      expect(response).to have_http_status(:ok)
      expect(json[:data].map { it[:value] }).to eq([ "+6591882045" ])
      expect(values).to eq([ %w[mobile personal +6591882045] ])
    end

    it "cannot reach another account's identity" do
      other = create(:app_identity, :email)
      delete api_v1_convoy_app_identity_path(other), headers: app_as(token)
      expect(response).to have_http_status(:not_found)
      expect(AppIdentity.exists?(other.id)).to be(true)
    end
  end

  describe "codes" do
    it "keeps a sign-in code for a value from cancelling a pending Add Mobile code (codes scoped by purpose and account)" do
      create(:app_account, first_name: "David", mobile: "+6591773301")
      app_add_identity(token, kind: "email", value: "rachel@gmail.com")
      confirm_token = app_confirm(token, account.identities.find_by(kind: "mobile"))
      post code_api_v1_convoy_app_identities_path, params: { kind: "mobile", value: "9177 3301", replace: true, confirm_token: }, headers: app_as(token), as: :json
      # someone asks a log-in code for the same mobile
      post code_api_v1_convoy_app_session_path, params: { mobile: "9177 3301" }, as: :json
      expect(AppSignInCode.where(target: "+6591773301", used_at: nil).pluck(:purpose)).to match_array(%w[change login])

      post verify_api_v1_convoy_app_identities_path, params: { kind: "mobile", value: "9177 3301", replace: true, confirm_token:, code: "123456" },
                                                     headers: app_as(token), as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :outcome)).to eq("moved")
    end

    it "replaces an older code of the same account and purpose" do
      2.times { post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "rachel@gmail.com", password: app_password }, headers: app_as(token), as: :json }
      expect(AppSignInCode.where(target: "rachel@gmail.com", used_at: nil).count).to eq(1)
    end

    it "keeps another account's pending code apart" do
      _other, other_token = app_user(mobile: "9177 3301", name: %w[David Tan])
      post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "x@google.com", tag: "work" }, headers: app_as(other_token), as: :json
      post code_api_v1_convoy_app_identities_path, params: { kind: "email", value: "x@google.com", tag: "work" }, headers: app_as(token), as: :json
      expect(AppSignInCode.where(target: "x@google.com", used_at: nil).count).to eq(2)
      post verify_api_v1_convoy_app_identities_path, params: { kind: "email", value: "x@google.com", tag: "work", code: "123456" }, headers: app_as(token), as: :json
      expect(response).to have_http_status(:ok)
      post verify_api_v1_convoy_app_identities_path, params: { kind: "email", value: "x@google.com", tag: "work", code: "123456" }, headers: app_as(other_token), as: :json
      expect(json.dig(:error, :message)).to eq("This email is on another Convoy account. Sign in with it there instead")
    end

    it "limits codes to 5 an hour per mobile or email, then allows again" do
      params = { kind: "email", value: "rachel@gmail.com", password: app_password }
      5.times { post code_api_v1_convoy_app_identities_path, params:, headers: app_as(token), as: :json }
      expect(response).to have_http_status(:ok)
      post code_api_v1_convoy_app_identities_path, params:, headers: app_as(token), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Too many codes were asked for. Wait an hour, then ask for a new code")
      travel 61.minutes
      post code_api_v1_convoy_app_identities_path, params:, headers: app_as(token), as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe "AppIdentity values" do
    it "are stored normalised, so a seed typed '9188 2045' or 'Rachel@X.com' still signs in" do
      other = create(:app_account, first_name: "Seeded")
      mobile = AppIdentity.create!(app_account: other, kind: "mobile", tag: "personal", value: "9177 3301", verified_at: Time.current)
      email = AppIdentity.create!(app_account: other, kind: "email", tag: "personal", value: " Seeded@Gmail.COM ", verified_at: Time.current)
      other.update!(password: app_password, password_set_at: Time.current)
      expect(mobile.value).to eq("+6591773301")
      expect(email).to have_attributes(value: "seeded@gmail.com", domain: "gmail.com")
      app_token(mobile: "+65 9177 3301")
      expect(json.dig(:data, :account, :id)).to eq(other.id)
      app_token(email: "Seeded@gmail.com", password: app_password)
      expect(json.dig(:data, :account, :id)).to eq(other.id)
    end

    it "keep a work email off personal providers and a mobile off other countries" do
      expect(build(:app_identity, :work, value: "x@gmail.com")).not_to be_valid
      expect(build(:app_identity, value: "+6561234567")).not_to be_valid
      expect(build(:app_identity, tag: "work")).not_to be_valid
    end
  end
end
