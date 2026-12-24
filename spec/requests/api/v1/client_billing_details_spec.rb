require "rails_helper"

# V8-B6: Billing Details as the prototype: the contact fills Send Invoices To, no PO on the client, three ways to pay
# (no "Default"), an optional Usual Pay Day for monthly clients.
RSpec.describe "Client billing details" do
  let(:company) { create(:company) }
  let(:staff) { create(:user, :admin, company:) }

  before { sign_in_as(staff) }

  def people(client) = within_tenant(company) { client.reload.billing_contacts.map { it.slice(:name, :email, :send_as, :attention).symbolize_keys } }
  def billing(client, **attrs) = patch(api_v1_finance_billing_path(client.id), params: { billing: attrs }, as: :json)

  it "starts Send Invoices To with the client's contact, only while nobody is saved" do
    post api_v1_clients_path, params: { client: { name: "Bright Steps", kind: "company", contact_name: "Mei Tan", email: "mei@bright.example" } }, as: :json
    expect(response).to have_http_status(:created), response.body
    client = within_tenant(company) { Client.find(json.dig(:data, :id)) }
    expect(people(client)).to eq([ { name: "Mei Tan", email: "mei@bright.example", send_as: "to", attention: true } ])

    patch api_v1_client_path(client), params: { client: { contact_name: "Lee Ann", email: "lee@bright.example" } }, as: :json
    expect(people(client).pluck(:email)).to eq([ "mei@bright.example" ])

    post api_v1_clients_path, params: { client: { name: "No Email Ltd", kind: "company", contact_name: "Sam" } }, as: :json
    expect(people(within_tenant(company) { Client.find(json.dig(:data, :id)) })).to be_empty
  end

  it "gives a site billed as its own company the client's contact until someone is saved" do
    client = within_tenant(company) { create(:client, name: "Mapletree", contact_name: "Jasmine Koh", email: "jk@mapletree.example") }
    post api_v1_client_sites_path(client), params: { client_site: { name: "Business City", own_billing: true, billing_name: "Mapletree BC Pte Ltd" } }, as: :json
    expect(response).to have_http_status(:created), response.body
    site = within_tenant(company) { ClientSite.find(json.dig(:data, :id)) }
    expect(people(site)).to eq([ { name: "Jasmine Koh", email: "jk@mapletree.example", send_as: "to", attention: true } ])

    post api_v1_client_sites_path(client), params: { client_site: { name: "Depot", own_billing: false } }, as: :json
    expect(people(within_tenant(company) { ClientSite.find(json.dig(:data, :id)) })).to be_empty
  end

  it "has no client PO any more" do
    client = within_tenant(company) { create(:client) }
    get api_v1_finance_billing_path(client.id)
    expect(json[:data]).not_to have_key(:default_po)
    billing(client, default_po: "PO-1", billing_name: "Acme Pte Ltd") # the old key is ignored
    expect(response).to have_http_status(:ok)
    expect(Client.column_names).not_to include("default_po")
  end

  it "starts a new client with its kind's choice and refuses a missing one" do
    within_tenant(company) do
      expect(create(:client, kind: "company").payment_timing).to eq("month")
      expect(create(:client, kind: "individual", name: "Tan Wei Ming", phone: "+65 9123 4567").payment_timing).to eq("before")
      expect(build(:client, payment_timing: "weekly")).not_to be_valid
    end
    client = within_tenant(company) { create(:client) }
    billing(client, payment_timing: nil)
    expect(response).to have_http_status(:unprocessable_content)
    expect(Client.unscoped.find(client.id).payment_timing).to eq("month")
  end

  it "keeps a Usual Pay Day only with After the trip, monthly, and words it" do
    client = within_tenant(company) { create(:client) }
    billing(client, pay_day: 15)
    expect(json.dig(:data, :payment)).to include(pay_day: 15, pay_day_text: "Usually pays on the 15th of the following month")
    billing(client, pay_day: 31)
    expect(json.dig(:data, :payment, :pay_day_text)).to eq("Usually pays on the last day of the following month")
    billing(client, pay_day: 32)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :fields, 0, :field)).to eq("pay_day")

    billing(client, payment_timing: "booking")
    expect(json.dig(:data, :payment)).to include(timing: "booking", pay_day: nil, pay_day_text: nil)
    billing(client, payment_timing: "before", pay_day: 10)
    expect(json.dig(:data, :payment, :pay_day)).to be_nil

    billing(client, payment_timing: "month", pay_day: 20)
    billing(client, pay_day: "")
    expect(json.dig(:data, :payment, :pay_day)).to be_nil
  end

  it "shows the Usual Pay Day on the Managed Clients Payment card (Client Balances rows: finance_client_invoices_spec)" do
    client = within_tenant(company) { create(:client, pay_day: 15) }
    get api_v1_client_path(client)
    expect(json.dig(:data, :payment)).to include(pay_day: 15, pay_day_text: "Usually pays on the 15th of the following month")
  end
end
