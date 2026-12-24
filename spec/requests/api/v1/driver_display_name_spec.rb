require "rails_helper"

# V3 I4 Preferred Name (Driver app), G5 (Convoy OS shows it beside the full name), G4 Display Name (the company's name for a
# driver: read-only in the Driver app, what every customer-facing payload sends).
RSpec.describe "Driver Preferred Name and Display Name" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:other) { create(:company, name: "Island Coaches") }
  let(:admin) { within_tenant(company) { create(:user, :admin, company:) } }
  let!(:f) do
    within_tenant(company) { { own: create(:driver, name: "Ahmad bin Rahman", phone: "+6591234567", display_name: "Mr Ahmad", display_set_at: Time.zone.local(2026, 12, 1, 9, 0)) } }
  end

  describe "Preferred Name in the Driver app (I4)" do
    before { integration_session.bearer_token = driver_token("91234567") }

    def account = DriverAccount.find_by!(phone: "+6591234567")

    it "saves it trimmed, returns it on the profile and the session, and caps it at 20 characters" do
      patch api_v1_driver_app_profile_path, params: { profile: { preferred_name: "  Ah   Mad " } }, as: :json
      expect(json.dig(:data, :preferred_name)).to eq("Ah Mad")
      get api_v1_driver_app_profile_path
      expect(json.dig(:data, :preferred_name)).to eq("Ah Mad")

      patch api_v1_driver_app_profile_path, params: { profile: { preferred_name: "A" * 21 } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :details, :preferred_name)).to be_present

      patch api_v1_driver_app_profile_path, params: { profile: { preferred_name: " " } }, as: :json
      expect(json.dig(:data, :preferred_name)).to be_nil
    end

    it "can be changed even when the full name is verified with Singpass" do
      account.update!(name: "Ahmad bin Rahman", singpass_verified_at: Time.current, singpass_fields: %w[name])
      patch api_v1_driver_app_profile_path, params: { profile: { preferred_name: "Mad" } }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(name: "Ahmad bin Rahman", preferred_name: "Mad")
    end
  end

  describe "Convoy OS Drivers (G5)" do
    it "lists the Preferred Name beside the full name, nil without one" do
      within_tenant(company) { create(:driver, name: "Siti Aminah", phone: "+6598887777") }
      account = DriverAccount.create!(phone: "+6591234567", preferred_name: "Mad")
      within_tenant(company) { f[:own].update!(driver_account: account) }
      sign_in_as(admin)
      get api_v1_drivers_path
      rows = json[:data].to_h { [ it[:name], it[:preferred_name] ] }
      expect(rows).to eq("Ahmad bin Rahman" => "Mad", "Siti Aminah" => nil)
    end
  end

  describe "Transport Company page in the Driver app (G4)" do
    let(:elsewhere) do
      within_tenant(other) { create(:driver, name: "Ahmad bin Rahman", phone: "+6591234567", display_name: "Captain A", display_set_at: Time.current) }
    end

    it "returns this company's own Display Name read-only, never another company's" do
      integration_session.bearer_token = driver_token("91234567")
      get api_v1_driver_app_company_path
      expect(json.dig(:data, :membership, :shown_to_customers)).to include(set: true, name: "Mr Ahmad", set_by: "SimpleDrive", set_at: be_present)
      expect(response.body).not_to include("Captain A")

      elsewhere
      get api_v1_driver_app_companies_path
      shown = json[:data].to_h { [ it.dig(:company, :name), it.dig(:shown_to_customers, :name) ] }
      expect(shown).to eq("SimpleDrive" => "Mr Ahmad", "Island Coaches" => "Captain A")
    end

    it "says not set when the company has none" do
      within_tenant(company) { f[:own].update!(display_name: nil, display_set_at: nil) }
      integration_session.bearer_token = driver_token("91234567")
      get api_v1_driver_app_company_path
      expect(json.dig(:data, :membership, :shown_to_customers)).to eq(set: false, name: nil, photo: nil, set_by: nil, set_at: nil)
    end
  end

  describe "what customers see" do
    let(:trip) { within_tenant(company) { create(:trip, title: "Shuttle") } }

    def occurrence(**attrs)
      @slot = (@slot || 0) + 1
      within_tenant(company) do
        day = Date.new(2026, 11, 3)
        TripOccurrence.create!(trip:, client: trip.client, date: day, start_time: 480, end_time: 540, starts_at: day.in_time_zone.change(hour: 8),
                               ends_at: day.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "TID#{SecureRandom.hex(2)}", run_key: "r#{SecureRandom.hex(3)}", slot_no: @slot, **attrs)
      end
    end

    it "sends the Display Name, else the first name, with the Display Photo, else the shared photo" do
      info = within_tenant(company) { occurrence(driver: f[:own]).decorate.customer_driver_info }
      expect(info).to eq(name: "Mr Ahmad", phone: "+6591234567", photo: nil)

      within_tenant(company) { f[:own].update!(display_name: nil, display_set_at: nil, photo: fixture_file_upload("photo.png", "image/png")) }
      info = within_tenant(company) { occurrence(driver: f[:own].reload).decorate.customer_driver_info }
      expect(info).to include(name: "Ahmad", photo: start_with("/api/v1/downloads/"))

      within_tenant(company) { f[:own].update!(display_name: "Mr Ahmad", display_set_at: Time.current, display_photo: fixture_file_upload("photo.png", "image/png")) }
      info = within_tenant(company) { occurrence(driver: f[:own].reload).decorate.customer_driver_info }
      expect(info).to include(name: "Mr Ahmad", photo: start_with("/api/v1/downloads/"))
    end

    it "sends a typed replacement or external driver by first name only" do
      within_tenant(company) do
        expect(occurrence(driver_name: "Lim Ah Kow", driver_phone: "+6590001111").decorate.customer_driver_info).to eq(name: "Lim", phone: "+65 9000 1111", photo: nil)
      end
    end

    it "keeps the full name for Convoy OS (driver_info)" do
      within_tenant(company) { expect(occurrence(driver: f[:own]).decorate.driver_info).to include(name: "Ahmad bin Rahman") }
    end
  end
end
