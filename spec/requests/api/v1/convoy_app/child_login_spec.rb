require "rails_helper"

# Convoy App Child Login (WIP D2): parent QR code (2 minutes, single use), Child Sign-In on the child's phone, child session
# scope, one phone per child / one child per phone, parent alerts, Sign Out revokes at once, boarding pass key.
RSpec.describe "Convoy App Child Login" do
  let!(:rachel) { app_user(mobile: "9188 2045", name: %w[Rachel Tan]) }
  let!(:david) { app_user(mobile: "9177 3301", name: %w[David Tan]) }
  let!(:grandma) { app_user(mobile: "9650 1187", name: [ "Mei Ling", "Tan" ]) }
  let!(:household) do
    Household.create!(name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2", created_by: rachel[0], billing_same: true).tap do |h|
      h.members.create!(app_account: rachel[0], status: :active, admin: true, billing_contact: true, relationship: "Mother", invited_via: :creator)
      h.members.create!(app_account: david[0], status: :active, relationship: "Father", invited_via: :manual)
      h.members.create!(app_account: grandma[0], status: :active, relationship: "Grandparent", invited_via: :manual)
    end
  end
  let!(:ethan) { household.dependants.create!(name: "Ethan Tan", birth_date: "2014-03-14", school_name: "St. Stephen's School", level: "Primary 6") }
  let!(:lucas) { household.dependants.create!(name: "Lucas Tan", birth_date: "2016-08-02", school_name: "St. Stephen's School", level: "Primary 4") }
  let(:child_phone) { { device_id: "ethan-phone", device_name: "iPhone 13", platform: "ios" } }

  def new_code(child = ethan, token: rachel[1])
    post child_login_code_api_v1_convoy_app_household_path(child.id), headers: app_as(token), as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data][:qr]
  end

  def child_sign_in(qr, phone = child_phone)
    integration_session.bearer_token = nil
    post api_v1_convoy_app_child_session_path, params: { code: qr, **phone }, as: :json
  end

  def signed_in_child(child = ethan, phone = child_phone)
    child_sign_in(new_code(child), phone)
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  def login_state(child = ethan, token: rachel[1])
    get child_login_api_v1_convoy_app_household_path(child.id), headers: app_as(token)
    json[:data]
  end

  describe "sign-in" do
    it "makes a 2-minute code, signs the child in once, and tells every adult with rights" do
      post child_login_code_api_v1_convoy_app_household_path(ethan.id), headers: app_as(rachel[1]), as: :json
      expect(json[:data]).to include(expires_in: 120)
      qr = json[:data][:qr]
      expect(qr).to start_with("CVK1.")
      expect(ChildSignInCode.last.code_digest).to eq(ChildSignInCode.digest(qr))
      expect(login_state).to include(state: "waiting", can_manage: true, session: nil)

      child_sign_in(qr)
      expect(response).to have_http_status(:created)
      data = json[:data]
      expect(data).to include(token_type: "Bearer", device: "iPhone 13", signed_in_by: hash_including(name: "Rachel Tan"))
      expect(data[:child]).to include(first_name: "Ethan", name: "Ethan Tan", level: "Primary 6", school_name: "St. Stephen's School")
      expect(data[:token]).to start_with("cvc_")
      expect(data[:pass_key]).to include(period: 30, format: "CVP1.<id>.<step>.<code>")
      expect(ChildSession.last.token_digest).to eq(Digest::SHA256.hexdigest(data[:token]))

      expect(login_state(token: david[1])).to include(state: "signed_in", session: hash_including(device: "iPhone 13", platform: "ios"))
      get api_v1_convoy_app_household_path, headers: app_as(rachel[1])
      expect(json[:data][:children].find { it[:id] == ethan.id }[:child_login]).to include(state: "signed_in", device: "iPhone 13")
      expect(json[:data][:children].find { it[:id] == lucas.id }[:child_login]).to include(state: "off")

      alerts = AppNotification.where(kind: "child_signed_in").index_by(&:app_account_id)
      expect(alerts.keys).to contain_exactly(rachel[0].id, david[0].id) # grandma: not Mother / Father / Admin / guardian
      expect(alerts[rachel[0].id]).to have_attributes(title: "Ethan signed in", target: "child_login", target_id: ethan.id,
                                                      body: "Child Login on an iPhone 13, by scanning your code. Sign out from Household any time.")
      expect(alerts[david[0].id].body).to eq("Child Login on an iPhone 13, by scanning Rachel's code. Sign out from Household any time.")
    end

    it "answers used, expired (time, Cancel, newer code) and not recognised" do
      qr = new_code
      child_sign_in(qr)
      child_sign_in(qr, child_phone.merge(device_id: "someone-else"))
      expect(response).to have_http_status(:unprocessable_content)
      expect(json[:error]).to include(code: "code_used", message: "This code was already used. Ask your parent to show a new one")

      qr = new_code(lucas)
      travel 121.seconds do
        child_sign_in(qr, device_id: "lucas-phone")
        expect(json[:error]).to include(code: "code_expired", message: "This code has expired. Ask your parent to show a new one")
      end

      qr = new_code(lucas)
      delete child_login_code_api_v1_convoy_app_household_path(lucas.id), headers: app_as(rachel[1])
      expect(response).to have_http_status(:no_content)
      child_sign_in(qr, device_id: "lucas-phone")
      expect(json[:error][:code]).to eq("code_expired")

      older = new_code(lucas)
      newer = new_code(lucas)
      child_sign_in(older, device_id: "lucas-phone")
      expect(json[:error][:code]).to eq("code_expired")
      child_sign_in(newer, device_id: "lucas-phone")
      expect(response).to have_http_status(:created)

      [ "https://example.com", "CVK1.made-up", "" ].each do |text|
        child_sign_in(text.presence || "x", device_id: "lucas-phone")
        expect(json[:error]).to include(code: "code_not_recognised", message: "This is not a Convoy sign-in code. Ask your parent to show a new one")
      end
    end

    it "spends a code once when two phones scan it at the same moment" do
      row, = ChildSignInCode.issue!(ethan, household.members.first)
      expect([ row.spend!, ChildSignInCode.find(row.id).spend! ]).to eq([ true, false ])
    end

    it "needs the phone's device id" do
      child_sign_in(new_code, device_id: "")
      expect(json[:error][:details]).to include(device_id: [ "can't be blank" ])
      expect(ChildSignInCode.last.used_at).to be_nil
    end
  end

  describe "rights" do
    it "lets only Mother / Father, the Admin and the child's guardians make codes or sign out" do
      expect(login_state(token: grandma[1])).to include(can_manage: false)
      post child_login_code_api_v1_convoy_app_household_path(ethan.id), headers: app_as(grandma[1]), as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json[:error]).to include(code: "not_allowed", message: "Only Ethan's parents or guardians can do this")
      delete child_login_api_v1_convoy_app_household_path(ethan.id), headers: app_as(grandma[1])
      expect(response).to have_http_status(:forbidden)

      DependantGuardian.create!(dependant: ethan, household_member: household.members.find_by(app_account: grandma[0]))
      new_code(ethan, token: grandma[1])
      post child_login_code_api_v1_convoy_app_household_path(lucas.id), headers: app_as(grandma[1]), as: :json
      expect(response).to have_http_status(:forbidden) # guardian of Ethan only
    end

    it "never reaches a child of another Family" do
      other = app_user(mobile: "9122 6688", name: %w[Daniel Lim])
      Household.create!(name: "Lim Family", postal: "123456", block: "1", street: "X", created_by: other[0], billing_same: true)
               .members.create!(app_account: other[0], status: :active, admin: true, relationship: "Father", invited_via: :creator)
      post child_login_code_api_v1_convoy_app_household_path(ethan.id), headers: app_as(other[1]), as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "child session" do
    it "works only on /app/child, and parent tokens do not work there" do
      token = signed_in_child[:token]
      get api_v1_convoy_app_child_session_path, headers: app_as(token)
      expect(response).to have_http_status(:ok)
      expect(json[:data]).not_to have_key(:token)
      expect(json[:data][:server_time]).to be_present
      expect(json[:data][:time_format]).to eq("12") # the transport company's

      get api_v1_convoy_app_home_path, headers: app_as(token)
      expect(response).to have_http_status(:unauthorized)
      get api_v1_convoy_app_household_path, headers: app_as(token)
      expect(response).to have_http_status(:unauthorized)
      get api_v1_convoy_app_child_session_path, headers: app_as(rachel[1])
      expect(response).to have_http_status(:unauthorized)
    end

    it "has no expiry but ends at once on Sign Out (API, socket ticket, boarding pass)" do
      data = signed_in_child
      session = ChildSession.last
      pass = ConvoyApp::ChildLogin::Pass.text(session)
      post api_v1_convoy_app_child_cable_ticket_path, headers: app_as(data[:token])
      ticket = json[:data][:ticket]

      travel 400.days do
        get api_v1_convoy_app_child_session_path, headers: app_as(data[:token])
        expect(response).to have_http_status(:ok)
      end

      delete child_login_api_v1_convoy_app_household_path(ethan.id), headers: app_as(david[1])
      expect(response).to have_http_status(:no_content)
      get api_v1_convoy_app_child_session_path, headers: app_as(data[:token])
      expect(response).to have_http_status(:unauthorized)
      expect(CableTicket.redeem(ticket)).to be_nil
      expect(ConvoyApp::ChildLogin::Pass.check(pass).state).to eq("invalid")
      expect(login_state).to include(state: "off", session: nil)
      expect(ethan.own_and_associated_audits.where(auditable_type: "ChildSession").reorder(:id).pluck(:action)).to eq(%w[create destroy])
    end

    it "keeps one phone per child and one child per phone" do
      first = signed_in_child[:token]
      second = signed_in_child(ethan, child_phone.merge(device_id: "ethan-new-phone", device_name: "Pixel 8"))[:token]
      get api_v1_convoy_app_child_session_path, headers: app_as(first)
      expect(response).to have_http_status(:unauthorized)
      expect(AppNotification.where(kind: "child_signed_in", app_account: rachel[0]).order(:id).last.body)
        .to eq("Child Login on a Pixel 8, by scanning your code. Ethan is now signed out on an iPhone 13. Sign out from Household any time.")

      signed_in_child(lucas, child_phone.merge(device_id: "ethan-new-phone"))
      get api_v1_convoy_app_child_session_path, headers: app_as(second)
      expect(response).to have_http_status(:unauthorized)
      expect(ChildSession.pluck(:dependant_id)).to eq([ lucas.id ])
      expect(AppNotification.find_by(kind: "child_signed_out", app_account: rachel[0])).to have_attributes(title: "Ethan signed out", target_id: ethan.id)
    end

    it "ends when the Family is deleted" do
      token = signed_in_child[:token]
      ConvoyApp::Households::Delete.discard!(household)
      get api_v1_convoy_app_child_session_path, headers: app_as(token)
      expect(response).to have_http_status(:unauthorized)
    end

    it "opens the WebSocket with a ticket" do
      token = signed_in_child[:token]
      post api_v1_convoy_app_child_cable_ticket_path, headers: app_as(token)
      expect(response).to have_http_status(:created)
      expect(CableTicket.redeem(json[:data][:ticket])).to eq(ChildSession.last)
    end
  end

  describe "boarding pass key" do
    it "is stored encrypted and makes 30-second passes the server checks" do
      data = signed_in_child
      session = ChildSession.last
      key = data[:pass_key]
      expect(ChildSession.connection.select_value("SELECT pass_secret FROM child_sessions WHERE id = #{session.id}")).not_to include(key[:secret])
      get api_v1_convoy_app_child_pass_key_path, headers: app_as(data[:token])
      expect(json[:data].except(:server_time)).to eq(key.except(:server_time))
      expect(Time.zone.parse(json[:data][:server_time])).to be_within(5.seconds).of(Time.current) # the phone draws passes on server time

      now = Time.zone.at(1_800_000_000)
      step = now.to_i / 30
      code = OpenSSL::HMAC.hexdigest("SHA256", [ key[:secret] ].pack("H*"), "#{key[:id]}:#{step}")[0, 20] # as the phone makes it
      text = "CVP1.#{key[:id]}.#{step}.#{code}"
      expect(ConvoyApp::ChildLogin::Pass.text(session, at: now)).to eq(text)

      expect(ConvoyApp::ChildLogin::Pass.check(text, at: now)).to have_attributes(state: "ok", session:)
      expect(ConvoyApp::ChildLogin::Pass.check(text, at: now + 30).state).to eq("ok") # clock a window off
      expect(ConvoyApp::ChildLogin::Pass.check(text, at: now - 30).state).to eq("ok") # the phone's clock a window ahead
      expect(ConvoyApp::ChildLogin::Pass.check(text, at: now + 61).state).to eq("old") # screenshot
      expect(ConvoyApp::ChildLogin::Pass.check(text.sub(/.\z/) { it == "0" ? "1" : "0" }, at: now).state).to eq("invalid")
      expect(ConvoyApp::ChildLogin::Pass.check("CVR1-R001-abc", at: now).state).to eq("invalid")
    end
  end
end
