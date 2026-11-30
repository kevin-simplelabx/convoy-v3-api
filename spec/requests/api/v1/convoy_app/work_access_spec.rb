require "rails_helper"

# Convoy App Work tab (A5, Q11, R9): a new account made on the Work tab links the shuttle of a client whose Staff Access
# domain is Live at once (no Accept card); otherwise Home shows the Request Access card, and Send Request goes to every
# transport company with a client on that domain, else to Convoy as a Company Lead (the person sees the same).
RSpec.describe "Convoy App Work tab and Request Access" do
  let(:phone) { app_phone }
  let!(:company) { create(:company, name: "SimpleDrive") }
  let!(:google) { within_tenant(company) { create(:client, name: "Google Asia Pacific", live_domains: %w[google.com]) } }

  def work_log_in(email)
    post work_code_api_v1_convoy_app_session_path, params: { email: }, as: :json
    post work_api_v1_convoy_app_session_path, params: { email:, code: "123456", **phone }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def home(token)
    get api_v1_convoy_app_home_path, headers: app_as(token)
    json[:data]
  end

  def request_access(token, **params) = post(api_v1_convoy_app_access_requests_path, params:, headers: app_as(token), as: :json)

  describe "a new Work-tab account on a Live domain" do
    it "links the shuttle at once, says so, and fills Your Name from the email" do
      data = work_log_in("mary.ann.lee@google.com")
      expect(data[:work_link]).to match(linked: [ a_hash_including(organisation: "Google Asia Pacific", company: "SimpleDrive") ],
                                     message: "Google Asia Pacific added you. Its shuttle is on Home",
                                     name_guess: { first_name: "Mary Ann", last_name: "Lee" })
      rider = ActsAsTenant.without_tenant { ClientRider.sole }
      expect(rider).to have_attributes(status: "accepted", matched_email: "mary.ann.lee@google.com", responded_at: be_present)
      account = AppAccount.find(data.dig(:account, :id))
      expect(account).to have_attributes(joined_via: "work")
      expect(account.notifications.count).to eq(0) # no Accept card, no invitation alert

      token = data[:token]
      patch api_v1_convoy_app_profile_path, params: { profile: { first_name: "Mary Ann", last_name: "Lee", accept_terms: true } }, headers: app_as(token), as: :json
      expect(home(token)).to include(work_access: nil, invitations: a_hash_including(organisations: []))
    end

    it "does not link a domain that is not Live, and a later log-in has no work_link" do
      within_tenant(company) { create(:client_email_domain, :confirmed, client: create(:client, name: "DBS Bank"), domain: "dbs.com") }
      data = work_log_in("tan@dbs.com")
      expect(data[:work_link]).to eq(linked: [], message: nil, name_guess: nil)
      expect(ActsAsTenant.without_tenant { ClientRider.count }).to eq(0)
      expect(work_log_in("tan@dbs.com")).not_to have_key(:work_link)
    end

    it "keeps Accept / Not Me for a work email added in Mobile and Emails" do
      _account, token = app_user
      app_add_identity(token, kind: "email", value: "rachel.tan@google.com", tag: "work")
      expect(json.dig(:data, :invitations)).to contain_exactly(a_hash_including(status: "invited", organisation: "Google Asia Pacific"))
      expect(home(token)[:work_access]).to be_nil # not made on the Work tab
    end
  end

  describe "Request Access" do
    let!(:data) { work_log_in("alex.wong@mapletree-investments.com.sg") }
    let(:token) { data[:token] }

    before do
      patch api_v1_convoy_app_profile_path, params: { profile: { first_name: "Alex", last_name: "Wong", accept_terms: true } }, headers: app_as(token), as: :json
    end

    it "shows the card with a company guess, and a domain no one has becomes a Convoy lead" do
      expect(home(token)[:work_access]).to eq(email: "alex.wong@mapletree-investments.com.sg", company_guess: "Mapletree Investments",
                                              company_name: nil, access_requested_at: nil)
      request_access(token, company_name: " ")
      expect(json.dig(:error, :message)).to eq("Enter your company")

      request_access(token, company_name: "Mapletree Investments", message: "Evening shuttle from MBC please")
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(company_name: "Mapletree Investments", email: "alex.wong@mapletree-investments.com.sg", access_requested_at: be_present)
      lead = CompanyLead.sole
      expect(lead).to have_attributes(domain: "mapletree-investments.com.sg", company_name: "Mapletree Investments", message: "Evening shuttle from MBC please",
                                      named_name: "Alex Wong", named_via: "alex.wong@mapletree-investments.com.sg", source: "Convoy app, Request Access")
      expect(AccessRequest.sole).to have_attributes(company_id: nil, company_lead_id: lead.id, name: "Alex Wong")
      expect(home(token)[:work_access]).to include(company_name: "Mapletree Investments", access_requested_at: be_present)

      request_access(token, company_name: "Mapletree")
      expect(json.dig(:error, :message)).to start_with("Access already requested on ")
    end

    it "goes to every transport company with a client on the domain (not declined), and the answer looks the same" do
      island = create(:company, name: "Island Coaches")
      eastern = create(:company, name: "Eastern Coaches")
      mbc = within_tenant(company) { create(:client, name: "Mapletree") }
      within_tenant(company) { create(:client_email_domain, client: mbc, domain: "mapletree-investments.com.sg") }
      within_tenant(island) { create(:client_email_domain, :confirmed, client: create(:client, name: "Mapletree SG"), domain: "mapletree-investments.com.sg") }
      within_tenant(eastern) { create(:client_email_domain, client: create(:client), domain: "mapletree-investments.com.sg", status: "declined") }

      request_access(token, company_name: "Mapletree Investments")
      expect(response).to have_http_status(:created)
      expect(json[:data].keys).to contain_exactly(:access_requested_at, :company_name, :email)
      expect(AccessRequest.order(:company_id).pluck(:company_id, :client_id)).to contain_exactly([ company.id, mbc.id ], [ island.id, be_present ])
      expect(CompanyLead.count).to eq(0)

      sign_in_as(create(:user, company:))
      get api_v1_access_requests_path
      expect(json[:data]).to contain_exactly(a_hash_including(name: "Alex Wong", email: "alex.wong@mapletree-investments.com.sg",
                                                              company_name: "Mapletree Investments", client: { id: mbc.id, name: "Mapletree" }))
      sign_in_as(create(:user, company: eastern))
      get api_v1_access_requests_path
      expect(json[:data]).to eq([])
    end

    it "hides the card and refuses once a shuttle links" do
      within_tenant(company) { create(:client_email_domain, :live, client: create(:client, name: "Mapletree"), domain: "mapletree-investments.com.sg") }
      rider = home(token)[:invitations][:organisations].sole
      post "/api/v1/app/organisations/shuttle/#{rider[:id]}/accept", headers: app_as(token), as: :json
      expect(home(token)[:work_access]).to be_nil
      request_access(token, company_name: "Mapletree")
      expect(json.dig(:error, :message)).to eq("Your company’s shuttle is already linked")
    end
  end

  it "is not for accounts made with a mobile or personal email" do
    _account, token = app_user
    request_access(token, company_name: "Google")
    expect(json.dig(:error, :message)).to eq("Request Access is for accounts made with a work email")
  end
end
