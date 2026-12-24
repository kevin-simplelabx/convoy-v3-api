require "rails_helper"

# Staff Access (C2, C3): a Managed Client's work email domains. The transport company sends one (an email with a single-use
# link to the client's contact), the contact confirms on a page the API renders, Convoy Admin approves or declines.
RSpec.describe "Staff Access" do
  let!(:company) { create(:company, name: "SimpleDrive") }
  let!(:user) { create(:user, company:, name: "SimpleDrive Ops") }
  let!(:google) { within_tenant(company) { create(:client, name: "Google Asia Pacific", kind: "company") } }
  let(:form) { { domain: " @Google.com ", contact_name: "Grace Lim", contact_email: "Grace.Lim@google.com" } }

  before { allow(ENV).to receive(:[]).and_call_original }

  def add(client = google, **attrs)
    post api_v1_client_email_domains_path(client), params: { email_domain: form.merge(attrs) }, as: :json
  end

  def show_link! = allow(ENV).to receive(:[]).with("STAFF_ACCESS_SHOW_LINK").and_return("1")
  def page_path(url) = URI(url).path

  describe "client card (company user)" do
    before { sign_in_as(user) }

    it "sends a confirmation: row sent, email to the contact with the link, cleaned values" do
      expect { add }.to have_enqueued_mail(StaffAccessMailer, :confirm)
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(domain: "google.com", contact_email: "grace.lim@google.com", status: "sent",
                                     status_label: "Waiting for the client to confirm", sent_by: "SimpleDrive Ops", can_resend: true)
      expect(json).not_to have_key(:dev_confirm_url)

      get api_v1_client_email_domains_path(google)
      expect(json[:data].pluck(:domain)).to eq(%w[google.com])
      expect(json[:meta]).to eq(available: true, reason: nil)
    end

    it "writes the email the note asks for" do
      add
      row = ClientEmailDomain.sole
      mail = StaffAccessMailer.confirm(row, "tok123")
      expect(mail.to).to eq([ "grace.lim@google.com" ])
      expect(mail.subject).to eq("Confirm @google.com for SimpleDrive in the Convoy App")
      expect(mail.text_part.body.to_s).to include("SimpleDrive wants to show its shuttles to everyone with an email at google.com in the Convoy App. Confirm?",
                                                  "/domain_confirmations/tok123", "works once, for 7 days")
    end

    it "checks the form as the HTML does" do
      [ [ { domain: "google" }, "Enter the email domain, for example google.com" ],
        [ { domain: "gmail.com", contact_email: "a@gmail.com" }, "Domain gmail.com is a personal email provider, not a company domain. Enter the company's own domain" ],
        [ { contact_name: " " }, "Enter the contact person at the client who confirms it" ],
        [ { contact_email: "grace@gmail.com" }, "The contact must have an email at google.com, so only someone inside the company can confirm" ],
        [ { contact_email: "grace@mail.google.com" }, "The contact must have an email at google.com, so only someone inside the company can confirm" ] ].each do |attrs, message|
        add(**attrs)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig(:error, :message)).to eq(message)
      end
      expect(ClientEmailDomain.count).to eq(0)
    end

    it "refuses a domain already on any client of the company unless declined; other companies may hold it" do
      add
      dbs = within_tenant(company) { create(:client, name: "DBS Bank") }
      add(dbs)
      expect(json.dig(:error, :message)).to eq("google.com is already on a client of yours. Enter a different domain, or remove it from that client first")

      ClientEmailDomain.sole.update!(status: "declined")
      add(dbs)
      expect(response).to have_http_status(:created)

      other = create(:company, name: "Island Coaches")
      within_tenant(other) { create(:client_email_domain, :live, client: create(:client), domain: "google.com") }
      add(domain: "google.com", contact_email: "x@google.com")
      expect(json.dig(:error, :message)).to eq("google.com is already on a client of yours. Enter a different domain, or remove it from that client first") # still SimpleDrive's own dbs row
      expect(ClientEmailDomain.where(domain: "google.com").count).to eq(3)
    end

    it "is only for company clients of a company with Corporate Shuttle" do
      person = within_tenant(company) { create(:client, name: "Tan", kind: "individual", phone: "+6591234567") }
      add(person)
      expect(json.dig(:error, :message)).to eq("Tan is not a company client. Staff Access is only for company clients")
      get api_v1_client_email_domains_path(person)
      expect(json[:meta]).to eq(available: false, reason: "not_company_client")

      company.update!(corporate_shuttle_enabled: false)
      add
      expect(json.dig(:error, :message)).to eq("Corporate Shuttle is not switched on for your company, so Staff Access is not available. Ask Convoy to switch it on")
      get api_v1_client_email_domains_path(google)
      expect(json[:meta]).to eq(available: false, reason: "corporate_shuttle_off")
    end

    it "Resend makes a new link (old one dies), only while waiting for the client" do
      show_link!
      add
      old = page_path(json[:dev_confirm_url])
      id = json.dig(:data, :id)
      expect { post resend_api_v1_client_email_domain_path(google, id) }.to have_enqueued_mail(StaffAccessMailer, :confirm)
      fresh = page_path(json[:dev_confirm_url])
      expect(fresh).not_to eq(old)

      get old
      expect(response).to have_http_status(:not_found)
      expect(response.body).to include("This link no longer works")
      post fresh, params: { answer: "confirm" }
      post resend_api_v1_client_email_domain_path(google, id)
      expect(json.dig(:error, :message)).to eq("This domain is not waiting for the client to confirm, so there is nothing to send again. Reload the page")
    end

    it "Remove deletes the row (audit kept); other companies' rows are not reachable" do
      add
      id = json.dig(:data, :id)
      delete api_v1_client_email_domain_path(google, id)
      expect(response).to have_http_status(:no_content)
      expect(ClientEmailDomain.count).to eq(0)
      expect(Audited::Audit.where(auditable_type: "ClientEmailDomain", action: "destroy").count).to eq(1)

      other = create(:company)
      row = within_tenant(other) { create(:client_email_domain, client: create(:client)) }
      delete api_v1_client_email_domain_path(google, row.id)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "Convoy Admin reads the card but cannot change it" do
    within_tenant(company) { create(:client_email_domain, client: google, domain: "google.com") }
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get api_v1_client_email_domains_path(google)
    expect(json[:data].pluck(:domain)).to eq(%w[google.com])
    add(domain: "alphabet.com", contact_email: "a@alphabet.com")
    expect(response).to have_http_status(:forbidden)
  end

  describe "confirmation page (public, rendered by the API)" do
    let!(:row) { within_tenant(company) { create(:client_email_domain, client: google, domain: "google.com") } }
    let!(:token) { row.issue_link.tap { row.save! } }
    let(:path) { "/domain_confirmations/#{token}" }

    it "opening it changes nothing; Confirm makes it wait for Convoy; the link works once" do
      get path
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/html")
      expect(response.body).to include("SimpleDrive wants to show its shuttles to everyone with an email at <strong>google.com</strong>", "This Is Not Right")
      expect(response.headers).to include("Cache-Control" => "no-store", "Referrer-Policy" => "no-referrer", "X-Frame-Options" => "DENY")
      expect(row.reload).to be_sent

      post path, params: { answer: "confirm" }
      expect(response.body).to include("You confirmed @google.com for SimpleDrive")
      expect(row.reload).to have_attributes(status: "confirmed", confirmed_at: be_present)

      post path, params: { answer: "not_right" }
      expect(response.body).to include("Already answered")
      expect(row.reload).to be_confirmed
    end

    it "This Is Not Right declines it with the client's reason; any other answer changes nothing" do
      post path
      post path, params: { answer: "yes" }
      expect(response.body).to include("This Is Not Right")
      expect(row.reload).to be_sent

      post path, params: { answer: "not_right" }
      expect(response.body).to include("We told SimpleDrive that @google.com is not right")
      expect(row.reload).to have_attributes(status: "declined", reason: "Client said this is not right", decided_by_name: "Grace Lim")
    end

    it "expires after 7 days, and an unknown link is a 404" do
      travel 8.days do
        get path
        expect(response.body).to include("This link has expired", "Ask SimpleDrive to send the confirmation again")
        post path, params: { answer: "confirm" }
        expect(row.reload).to be_sent
      end
      get "/domain_confirmations/nope"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "Convoy Admin › Staff Access Requests" do
    let!(:island) { create(:company, name: "Island Coaches") }
    let!(:sent) { within_tenant(company) { create(:client_email_domain, client: google, domain: "google.com", sent_at: 1.hour.ago) } }
    let!(:waiting) do
      within_tenant(island) { create(:client_email_domain, :confirmed, client: create(:client, name: "Google SG"), domain: "google.com", sent_at: 2.days.ago) }
    end
    let!(:live) do
      other = create(:company, name: "Eastern Coaches")
      within_tenant(other) { create(:client_email_domain, :live, client: create(:client, name: "Google EC"), domain: "google.com", sent_at: 3.days.ago) }
    end

    before { sign_in_as(create(:user, :convoy_admin, name: "Kevin (Convoy)")) }

    it "lists every company's domains, waiting for Convoy first, with Also Live for and the Waiting count" do
      get api_v1_staff_access_requests_path
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data].pluck(:id)).to eq([ waiting.id, sent.id, live.id ])
      expect(json[:data][0]).to include(company: { id: island.id, name: "Island Coaches" }, client: a_hash_including(name: "Google SG"),
                                        status_label: "Waiting for Convoy to approve", can_decide: true, also_live_for: [ "Eastern Coaches" ])
      expect(json[:data][2]).to include(status: "live", also_live_for: [])
      expect(json[:meta]).to include(waiting: 1, count: 3)

      get api_v1_staff_access_requests_path, params: { status: "live" }
      expect(json[:data].pluck(:id)).to eq([ live.id ])
    end

    it "approves or declines only confirmed rows" do
      patch approve_api_v1_staff_access_request_path(waiting)
      expect(json[:data]).to include(status: "live", decided_by: "Kevin (Convoy)", reason: nil, can_decide: false)
      patch decline_api_v1_staff_access_request_path(waiting)
      expect(json.dig(:error, :message)).to eq("This domain is not confirmed by the client yet, so it cannot be declined. Wait for the client to confirm it")
      patch approve_api_v1_staff_access_request_path(sent)
      expect(json.dig(:error, :message)).to eq("This domain is not confirmed by the client yet, so it cannot be approved. Wait for the client to confirm it")

      waiting.reload.update!(status: "confirmed")
      patch decline_api_v1_staff_access_request_path(waiting)
      expect(json[:data]).to include(status: "declined", reason: "Not confirmed as the client’s domain")
    end

    it "is Convoy Admin only" do
      sign_in_as(user)
      get api_v1_staff_access_requests_path
      expect(response).to have_http_status(:forbidden)
      patch approve_api_v1_staff_access_request_path(waiting)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
