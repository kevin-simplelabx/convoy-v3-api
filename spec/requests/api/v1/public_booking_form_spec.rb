require "rails_helper"

# Public Booking Form settings (V7-E1): defaults until saved, short name rules (unique, old ones kept), rate card, vehicle
# types offered, show the estimate, who may change it.
RSpec.describe "Public Booking Form settings" do
  let(:company) { create(:company, code: "SD", name: "SimpleDrive Pte Ltd") }
  let(:user) { create(:user, company:, name: "Ops Amy", permissions: []) }
  let!(:f) do
    within_tenant(company) do
      van = create(:vehicle_type, name: "13-seater", seats: 13)
      bus = create(:vehicle_type, name: "Coach", seats: 40)
      standard = RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ van ]))
      contract = RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Contract", types: [ van, bus ]))
      { van:, bus:, standard:, contract: }
    end
  end

  before { sign_in_as(user) }

  def show
    get api_v1_public_booking_form_path
    expect(response).to have_http_status(:ok), response.body
    json[:data]
  end

  def save(status = :ok, **params)
    patch api_v1_public_booking_form_path, params:, as: :json
    expect(response).to have_http_status(status), response.body
    status == :ok ? json[:data] : json[:error]
  end

  def other_form(**attributes)
    other = create(:company, code: "HC", name: "Harbour Coaches")
    within_tenant(other) { PublicBookingForm.create!(attributes) }
  end

  it "shows the defaults without saving anything: closed, a name from the company's, the types priced on the default card" do
    data = show
    expect(data).to include(enabled: false, saved: false, slug: "simpledrive", url: "https://convoy.sg/simpledrive/booking",
                            show_estimate: true, rate_card_id: nil, vehicle_type_ids: [ f[:van].id ], requests_count: 0, set_by: nil, can_edit: true)
    expect(data[:card]).to include(id: f[:standard].id, default: true)
    expect(data[:vehicle_types].map { [ it[:id], it[:offered], it[:priced] ] }).to eq([ [ f[:van].id, true, true ], [ f[:bus].id, false, false ] ])
    expect(data[:rate_cards].to_h { [ it[:id], it[:priced_vehicle_type_ids] ] }).to eq(f[:standard].id => [ f[:van].id ], f[:contract].id => [ f[:van].id, f[:bus].id ])
    expect(within_tenant(company) { PublicBookingForm.count }).to eq(0)
  end

  it "suggests a numbered name when another company has it" do
    other_form(slug: "simpledrive")
    expect(show[:slug]).to eq("simpledrive2")
  end

  it "opens the form and records who saved it" do
    data = save(enabled: true)
    expect(data).to include(enabled: true, saved: true, slug: "simpledrive", vehicle_type_ids: [ f[:van].id ])
    expect(data[:set_by]).to eq(id: user.id, name: "Ops Amy")
    expect(data[:set_at]).to be_present
  end

  it "changes only what is sent; the default card is stored as none" do
    save(rate_card_id: f[:contract].id, vehicle_type_ids: [ f[:bus].id ], show_estimate: false)
    data = save(enabled: true)
    expect(data).to include(rate_card_id: f[:contract].id, vehicle_type_ids: [ f[:bus].id ], show_estimate: false)

    expect(save(rate_card_id: f[:standard].id)).to include(rate_card_id: nil, vehicle_type_ids: [ f[:bus].id ])
    expect(within_tenant(company) { PublicBookingForm.current.rate_card_id }).to be_nil
    expect(data[:vehicle_types].find { it[:id] == f[:bus].id }).to include(offered: true, priced: true)
  end

  it "prices with the default card once the picked one is archived" do
    save(rate_card_id: f[:contract].id)
    within_tenant(company) { RateCards::ChangeState.call(card: f[:contract].reload, action: :archive) }
    expect(show).to include(rate_card_id: nil, card: include(id: f[:standard].id))
  end

  it "keeps replaced short names, and lets the company take one of them back" do
    save(slug: "Simple Drive!")
    expect(save(slug: "sdbus")).to include(slug: "sdbus", old_slugs: [ "simpledrive" ])
    expect(save(slug: "simpledrive")).to include(slug: "simpledrive", old_slugs: [ "sdbus" ])
  end

  it "keeps only the last 10 replaced short names" do
    save(slug: "name0")
    (1..11).each { |i| save(slug: "name#{i}") }
    expect(show[:old_slugs]).to eq((1..10).map { "name#{it}" })
  end

  it "refuses a short name another company has or had" do
    other_form(slug: "harbour", old_slugs: [ "harbourold" ])
    %w[harbour HarbourOld].each { |slug| expect(save(:unprocessable_content, slug:)).to include(code: "slug_taken") }
    expect(within_tenant(company) { PublicBookingForm.count }).to eq(0)
  end

  it "shortens and cleans the name as the prototype does" do
    expect(save(slug: "Simple Co-#{'a' * 40}")[:slug]).to eq("simpleco#{'a' * 22}")
    [ "", "--", "company" ].each { |slug| expect(save(:unprocessable_content, slug:)).to include(code: "slug_required") }
  end

  it "needs at least one vehicle type the company uses, and a card from the list" do
    expect(save(:unprocessable_content, vehicle_type_ids: [])).to include(code: "vehicle_type_required")
    within_tenant(company) { DisabledVehicleType.create!(vehicle_type: f[:bus]) }
    expect(save(:unprocessable_content, vehicle_type_ids: [ f[:bus].id ])[:message]).to eq("One of the vehicle types is not one your company offers. Pick vehicle types from the list")
    expect(save(:unprocessable_content, rate_card_id: 0)[:message]).to eq("That rate card is not available any more. Pick a rate card from the list")
  end

  it "stops offering a type the company turns off" do
    save(vehicle_type_ids: [ f[:van].id, f[:bus].id ])
    within_tenant(company) { DisabledVehicleType.create!(vehicle_type: f[:bus]) }
    data = show
    expect(data[:vehicle_type_ids]).to eq([ f[:van].id ])
    expect(data[:vehicle_types].pluck(:id)).to eq([ f[:van].id ])
  end

  it "lets a Convoy Admin read but not change" do
    admin = create(:user, :convoy_admin)
    sign_in_as(admin)
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    expect(show[:can_edit]).to be(false)
    save(:forbidden, enabled: true)
  end

  it "asks a Convoy Admin to pick a company first" do
    sign_in_as(create(:user, :convoy_admin))
    get api_v1_public_booking_form_path
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "needs a sign-in" do
    integration_session.bearer_token = nil
    get api_v1_public_booking_form_path
    expect(response).to have_http_status(:unauthorized)
  end
end
