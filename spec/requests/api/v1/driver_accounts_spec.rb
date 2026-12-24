require "rails_helper"

# Convoy Admin > Sign-ups (V5-A4): every Driver account with its connections, Edit details, Suspend (signs out, refuses
# sign-in and new work, companies see account_suspended), Lift, Delete at once; Transport Companies with UEN, contact,
# usage, fleet size and drivers connected.
RSpec.describe "Sign-ups" do
  let(:admin) { create(:user, :convoy_admin, name: "Convoy Admin") }
  let(:simpledrive) { create(:company, name: "SimpleDrive") }
  let(:island) { create(:company, name: "Island Coaches") }
  let!(:kelvin) { DriverAccount.create!(phone: "+6593775502", name: "Kelvin Ong", email: "kelvin.ong88@gmail.com", country: "SG", created_at: 2.days.ago) }
  let!(:faizal) { DriverAccount.create!(phone: "+6598321180", name: "Muhammad Faizal", country: "SG", created_at: 10.days.ago) }
  let!(:own) { within_tenant(simpledrive) { create(:driver, name: "Kelvin O", phone: kelvin.phone, joined_at: 30.days.ago) } }
  let!(:invite) { within_tenant(island) { create(:driver, name: "Kelvin", phone: kelvin.phone, status: :pending) } }
  let!(:left) do
    within_tenant(island) { create(:driver, name: "Faizal", phone: faizal.phone, status: :past, driver_account: faizal, left_at: 5.days.ago) }
  end

  def account_path(account, action = nil)
    action ? public_send(:"#{action}_api_v1_driver_account_path", account) : api_v1_driver_account_path(account)
  end

  describe "drivers" do
    it "lists accounts newest first with their connections, and searches" do
      sign_in_as(admin)
      get api_v1_driver_accounts_path
      expect(json[:data].pluck(:name)).to eq([ "Kelvin Ong", "Muhammad Faizal" ])
      expect(json[:meta]).to include(count: 2, counts: { drivers: 2, companies: 2 })
      row = json[:data].first
      expect(row).to include(phone_display: "+65 9377 5502", email: "kelvin.ong88@gmail.com", region: { code: "SG", name: "Singapore" },
                             status: "active", suspension: nil, connected_count: 2)
      expect(row[:connections].map { [ it.dig(:company, :name), it[:status] ] }).to eq([ %w[SimpleDrive active], [ "Island Coaches", "pending" ] ])
      expect(json[:data].last[:connections]).to contain_exactly(include(status: "ended", since: left.reload.left_at.as_json))
      expect(json[:data].last[:connected_count]).to eq(0)

      { "9377 55" => [ "Kelvin Ong" ], "FAIZAL" => [ "Muhammad Faizal" ], "gmail" => [ "Kelvin Ong" ],
        "island" => [ "Kelvin Ong", "Muhammad Faizal" ], "nobody" => [] }.each do |q, names|
        get api_v1_driver_accounts_path, params: { q: }
        expect(json[:data].pluck(:name)).to eq(names), q
      end
    end

    it "edits the details; a new mobile follows the companies and is unverified" do
      kelvin.update!(phone_verified_at: Time.current, email_verified_at: Time.current)
      sign_in_as(admin)
      patch account_path(kelvin), params: { driver_account: { name: " ", phone: "+6590000000" } }, as: :json
      expect(json[:error]).to include(message: "Enter the driver's name")
      patch account_path(kelvin), params: { driver_account: { name: "Kelvin", phone: "9123" } }, as: :json
      expect(json[:error]).to include(message: "9123 is not a valid mobile number. Check it and enter it again with your region's code, like +65 9123 4567")
      patch account_path(kelvin), params: { driver_account: { name: "Kelvin", phone: faizal.phone } }, as: :json
      expect(json[:error]).to include(message: "+65 9832 1180 is already used for another Driver account. Enter a different number")

      patch account_path(kelvin), params: { driver_account: { name: "Kelvin Ong Jr", phone: "+65 9377 5599", email: "", country: "MY" } }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(name: "Kelvin Ong Jr", phone: "+6593775599", email: nil, region: { code: "MY", name: "Malaysia" })
      expect(kelvin.reload).to have_attributes(phone_verified_at: nil, email_verified_at: nil)
      expect([ own, invite ].map { it.reload.phone }).to eq([ "+6593775599" ] * 2)
    end

    it "suspends with a reason: signed out, no sign-in, no new work; Lift lets them back" do
      token = driver_token(kelvin.phone)
      bus = within_tenant(simpledrive) { create(:vehicle) }
      sign_in_as(admin)

      post account_path(kelvin, :suspend), params: { reason: " " }, as: :json
      expect(json[:error]).to include(code: "reason_required")
      post account_path(kelvin, :suspend), params: { reason: "Licence expired; asked to upload a new one" }, as: :json
      expect(json[:data]).to include(status: "suspended", suspension: include(reason: "Licence expired; asked to upload a new one", by: "Convoy Admin"))
      expect(kelvin.jwts.count).to eq(0)
      post account_path(kelvin, :suspend), params: { reason: "again" }, as: :json
      expect(json[:error]).to include(code: "already_suspended")

      get api_v1_driver_app_session_path, headers: as(token)
      expect(response).to have_http_status(:unauthorized)
      driver_token(kelvin.phone)
      expect(response).to have_http_status(:forbidden)
      expect(json[:error]).to include(code: "suspended")

      sign_in_as(create(:user, :admin, company: simpledrive))
      get api_v1_drivers_path
      expect(json[:data].find { it[:id] == own.id }).to include(account_suspended: true)
      post api_v1_vehicle_driver_schedules_path(bus), params: { vehicle_driver_schedule: { driver_id: own.id, starts_on: Date.current } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :details, :driver)).to match([ a_string_ending_with("is suspended by Convoy and cannot be given trips. Pick another driver") ])

      sign_in_as(admin)
      post account_path(kelvin, :lift)
      expect(json[:data]).to include(status: "active", suspension: nil)
      expect(driver_token(kelvin.phone)).to be_present
    end

    it "keeps a suspended operator driver off a bus; work given before stays editable" do
      within_tenant(simpledrive) do
        bus = create(:vehicle, operator: create(:operator))
        managed = create(:operator_driver, operator: bus.operator, phone: kelvin.phone, driver_account: kelvin)
        kelvin.update!(suspended_at: Time.current, suspended_reason: "Licence expired")
        expect(managed.reload.update(vehicle: bus)).to be(false)
        expect(managed.errors.full_messages).to eq([ "Bus #{managed.name} is suspended by Convoy and cannot be given trips. Pick another driver" ])
        expect { OperatorDrivers::AssignPreview.call(driver: managed, vehicle: bus) }.to raise_error(ApplicationService::Error)
        expect(managed.reload.update(notes: "Off until the new licence")).to be(true)
      end
    end

    it "deletes at once; the companies keep their records" do
      driver_token(kelvin.phone)
      sign_in_as(admin)
      delete account_path(kelvin)
      expect(response).to have_http_status(:no_content)
      expect(DriverAccount.exists?(kelvin.id)).to be(false)
      expect(own.reload).to have_attributes(status: "past", driver_account_id: nil, name: "Kelvin O")
      expect(invite.reload).to have_attributes(status: "declined", driver_account_id: nil)
      expect(DriverJwt.where(driver_account_id: kelvin.id)).to be_empty
    end

    it "is for Convoy Admin only" do
      sign_in_as(create(:user, :owner, company: simpledrive))
      get api_v1_driver_accounts_path
      expect(response).to have_http_status(:forbidden)
      post account_path(kelvin, :suspend), params: { reason: "x" }, as: :json
      expect(response).to have_http_status(:forbidden)
      delete account_path(kelvin)
      expect(response).to have_http_status(:forbidden)
      expect(kelvin.reload).not_to be_suspended
    end
  end

  describe "transport companies" do
    it "shows UEN, contact, usage, fleet size and drivers connected, and searches" do
      within_tenant(simpledrive) do
        create(:user, :owner, company: simpledrive, name: "Mary Goh", email: "mary@simpledrive.sg", mobile: "+6591127788")
        create_list(:vehicle, 2)
        create(:vehicle, operator: create(:operator))
        create(:operator_driver, phone: kelvin.phone, status: :pending, driver_account: kelvin) # same person twice: counted once
      end
      simpledrive.update!(uen: "201912345k", activated_at: 1.day.ago)
      island.update!(status: :suspended)
      sign_in_as(admin)

      get api_v1_companies_path, params: { sort: "newest" }
      expect(json[:data].pluck(:name)).to eq([ "Island Coaches", "SimpleDrive" ])
      sd = json[:data].last
      expect(sd).to include(uen: "201912345K", usage: "using", fleet_size: 2, drivers_connected: 1,
                            admin: { name: "Mary Goh", email: "mary@simpledrive.sg", mobile: "+6591127788" })
      expect(json[:data].first).to include(usage: "suspended", uen: nil, drivers_connected: 1)

      { "2019123" => [ "SimpleDrive" ], "mary goh" => [ "SimpleDrive" ], "island" => [ "Island Coaches" ] }.each do |q, names|
        get api_v1_companies_path, params: { q: }
        expect(json[:data].pluck(:name)).to eq(names), q
      end
    end

    it "keeps the UEN valid and unique; the company sets its own" do
      simpledrive.update!(uen: "201912345K")
      expect(island.update(uen: "201912345K")).to be(false)
      expect(island.errors[:uen]).to eq([ "is used by another company" ])
      expect(island.update(uen: "12345")).to be(false)
      Country.find("TW").update!(open: true)
      expect(create(:company, country: "TW").update(uen: "24536806")).to be(true)

      sign_in_as(create(:user, :owner, company: island))
      patch api_v1_company_path(island), params: { company: { uen: "200811890w" } }, as: :json
      expect(json[:data]).to include(uen: "200811890W")
    end

    it "becomes Using Convoy when its first run ends" do
      expect(simpledrive.usage).to eq("new")
      Companies::Activate.call(simpledrive.id, at: 1.hour.ago)
      first = simpledrive.reload.activated_at
      Companies::Activate.call(simpledrive.id)
      expect(simpledrive.reload).to have_attributes(activated_at: first, usage: "using")
    end
  end
end
