require "rails_helper"

# V4-B3: Partner Apps, kept by Convoy Admin, read by every OS user, picked on a trip that needs the main contractor's app.
RSpec.describe "Partner Apps" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :convoy_admin) }
  let(:body) { { partner_app: { name: "Eastern Driver", android_package: "sg.eastern.driver", ios_app_id: "id1590012345", ios_url_scheme: "easterndriver://" } } }

  it "lets Convoy Admin add, edit and delete, and every user read" do
    sign_in_as(admin)
    post api_v1_partner_apps_path, params: body, as: :json
    expect(response).to have_http_status(:created), json.inspect
    expect(json[:data]).to include(name: "Eastern Driver", android_package: "sg.eastern.driver", ios_app_id: "1590012345", active: true)
    id = json.dig(:data, :id)
    post api_v1_partner_apps_path, params: { partner_app: { name: "eastern driver", android_package: "x.y.z" } }, as: :json
    expect(json.dig(:error, :details, :name)).to eq([ "eastern driver is already a partner app. Use it, or enter a different name" ])
    post api_v1_partner_apps_path, params: { partner_app: { name: "No store" } }, as: :json
    expect(json.dig(:error, :details, :base)).to eq([ "Enter the Android package id or the Apple App Store id" ])
    post api_v1_partner_apps_path, params: { partner_app: { name: "Bad", android_package: "nodots" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    patch api_v1_partner_app_path(id), params: { partner_app: { active: false } }, as: :json
    expect(json.dig(:data, :active)).to be(false)

    sign_in_as(create(:user, :admin, company:))
    get api_v1_partner_apps_path
    expect(json[:data].pluck(:name)).to eq([ "Eastern Driver" ])
    get api_v1_partner_apps_path(active: true)
    expect(json[:data]).to eq([])
    post api_v1_partner_apps_path, params: body, as: :json
    expect(response).to have_http_status(:forbidden)
    patch api_v1_partner_app_path(id), params: { partner_app: { name: "X" } }, as: :json
    expect(response).to have_http_status(:forbidden)
    delete api_v1_partner_app_path(id)
    expect(response).to have_http_status(:forbidden)

    sign_in_as(admin)
    delete api_v1_partner_app_path(id)
    expect(response).to have_http_status(:no_content)
  end

  describe "on a trip" do
    let!(:partner) { PartnerApp.create!(name: "Eastern Driver", android_package: "sg.eastern.driver") }
    let!(:off) { PartnerApp.create!(name: "Old App", android_package: "sg.old.app", active: false) }
    let!(:f) { within_tenant(company) { { client: create(:client, kind: :transport_company), type: create(:vehicle_type), bus: create(:vehicle) } } }
    let(:ops) { create(:user, :admin, company:) }

    def trip(**extra)
      { kind: "ad_hoc", client_id: f[:client].id, starts_on: "2026-11-02", start_time: "08:00", end_time: "09:15", pax: 5,
        stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
        vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ] }.merge(extra)
    end


    before { sign_in_as(ops) }

    it "keeps the app only while Require Main Contractor App is on, and refuses one that is switched off" do
      post api_v1_trips_path, params: { trip: trip(require_contractor_app: true, partner_app_id: partner.id) }, as: :json
      expect(json.dig(:data, :partner_app)).to include(id: partner.id, name: "Eastern Driver", android_package: "sg.eastern.driver")
      id = json.dig(:data, :id)
      patch api_v1_trip_path(id), params: { trip: { require_contractor_app: false } }, as: :json
      expect([ json.dig(:data, :partner_app_id), json.dig(:data, :partner_app) ]).to eq([ nil, nil ])
      post api_v1_trips_path, params: { trip: trip(require_contractor_app: true, partner_app_id: off.id) }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :details, :partner_app)).to eq([ "Old App is switched off. Pick another app, or turn it on in Partner Apps" ])
    end

    it "does not delete an app a trip uses, and lets it go once that trip is deleted" do
      post api_v1_trips_path, params: { trip: trip(require_contractor_app: true, partner_app_id: partner.id) }, as: :json
      trip_id = json.dig(:data, :id)
      sign_in_as(admin)
      delete api_v1_partner_app_path(partner)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("1 trip still uses this app. Switch it off instead, or change those trips first")

      sign_in_as(ops)
      delete api_v1_trip_path(trip_id)
      expect(response).to have_http_status(:no_content)
      sign_in_as(admin)
      delete api_v1_partner_app_path(partner)
      expect(response).to have_http_status(:no_content)
      expect(within_tenant(company) { Trip.with_discarded.find(trip_id).partner_app_id }).to be_nil
    end
  end
end
