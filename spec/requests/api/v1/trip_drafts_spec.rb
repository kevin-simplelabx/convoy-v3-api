require "rails_helper"

RSpec.describe "Trip drafts (V5-F3)" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }
  let(:other) { create(:user, company:) }
  let(:id) { SecureRandom.uuid }
  let(:form) { { kind: "Ad Hoc / Charter", title: "Airport run", customer: "Google", date: "2026-12-24", pts: [ "Changi T3", "", "Sentosa", "MBC" ], price: 0 } }

  before { sign_in_as(user) }

  def put_draft(draft_id = id, body = form) = put(api_v1_trip_draft_path(draft_id), params: { draft: { form: body } }, as: :json)

  it "creates a draft on the first PUT and replaces it on the next, keeping first_saved_at" do
    put_draft
    expect(response).to have_http_status(:created), json.inspect
    expect(json[:data]).to include(id:, title: "Airport run", client_name: "Google", kind: "Ad Hoc / Charter", stops_count: 3,
                                   first_stops: %w[Changi\ T3 Sentosa], trip_date: "2026-12-24")
    first = json.dig(:data, :first_saved_at)

    put_draft(id, form.merge(title: "Airport run 2", pts: [ "Changi T3" ]))
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to include(title: "Airport run 2", stops_count: 1, first_stops: [ "Changi T3" ], first_saved_at: first)
    expect(TripDraft.unscoped.where(id:).count).to eq(1)
  end

  it "lists own drafts newest first without the form, and shows one with its form" do
    old = SecureRandom.uuid
    put_draft(old, form.merge(title: "Old"))
    put_draft
    get api_v1_trip_drafts_path
    expect(json[:data].pluck(:title)).to eq([ "Airport run", "Old" ])
    expect(json[:data].first).not_to have_key(:form)

    get api_v1_trip_draft_path(id)
    expect(json.dig(:data, :form)).to include(title: "Airport run", pts: [ "Changi T3", "", "Sentosa", "MBC" ])
  end

  it "does not start a draft with nothing worth keeping, but keeps saving one that was emptied" do
    put_draft(id, { kind: "Ad Hoc / Charter", pts: [ "", "" ], price: 0 })
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("empty_draft")

    put_draft
    put_draft(id, { kind: "Ad Hoc / Charter", pts: [] })
    expect(response).to have_http_status(:ok)
    expect(json.dig(:data, :stops_count)).to eq(0)
  end

  it "refuses a form over 200 KB and an id that is not a uuid" do
    put_draft(id, form.merge(notes: "x" * 210_000))
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("form_too_big")

    put_draft("not-a-uuid")
    expect(response).to have_http_status(:not_found)
  end

  it "stops at 50 drafts per user" do
    within_tenant(company) { create_list(:trip_draft, 50, user:, company:) }
    put_draft
    expect(json.dig(:error, :code)).to eq("too_many_drafts")
  end

  it "is private to the owner: others get 404 on show / delete, and their list is empty" do
    put_draft
    sign_in_as(other)
    get api_v1_trip_drafts_path
    expect(json[:data]).to eq([])
    get api_v1_trip_draft_path(id)
    expect(response).to have_http_status(:not_found)
    delete api_v1_trip_draft_path(id)
    expect(response).to have_http_status(:not_found)
    put_draft
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("id_taken")
    expect(TripDraft.unscoped.find(id).user_id).to eq(user.id)
  end

  it "does not let a Convoy Admin keep drafts" do
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    put_draft
    expect(response).to have_http_status(:forbidden)
  end

  it "deletes on DELETE" do
    put_draft
    delete api_v1_trip_draft_path(id)
    expect(response).to have_http_status(:no_content)
    expect(TripDraft.unscoped.where(id:)).to be_none
  end

  describe "POST /trips with trip_draft_id" do
    let(:client) { within_tenant(company) { create(:client) } }
    let(:vehicle_type) { within_tenant(company) { create(:vehicle_type) } }
    let(:trip) do
      { kind: "ad_hoc", client_id: client.id, starts_on: "2026-12-24", start_time: "08:00", end_time: "09:15", pax: 10,
        vehicle_requirements_attributes: [ { vehicle_type_id: vehicle_type.id, count: 1 } ],
        stops_attributes: [ { position: 0, name: "A", use: "pu", lat: 1.3, lng: 103.8 }, { position: 1, name: "B", use: "do", lat: 1.31, lng: 103.81 } ] }
    end

    it "deletes the draft in the same create, and only the user's own" do
      put_draft
      mine = id
      theirs = within_tenant(company) { create(:trip_draft, user: other, company:) }
      post api_v1_trips_path, params: { trip:, trip_draft_id: theirs.id }, as: :json
      expect(TripDraft.unscoped.where(id: theirs.id)).to exist

      post api_v1_trips_path, params: { trip:, trip_draft_id: mine }, as: :json
      expect(response).to have_http_status(:created), json.inspect
      expect(TripDraft.unscoped.where(id: mine)).to be_none
    end

    it "keeps the draft when the trip is refused" do
      put_draft
      post api_v1_trips_path, params: { trip: trip.merge(kind: "nope"), trip_draft_id: id }, as: :json
      expect(response).not_to have_http_status(:created)
      expect(TripDraft.unscoped.where(id:)).to exist
    end
  end
end
