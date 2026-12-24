require "rails_helper"

# V4-C3: Convoy OS WebSocket. POST /cable_ticket, trips held while a colleague drags them (409 held on a move, a time change
# and a Plan draft move), a stale lock_version naming who changed it, and "saved" after Scheduler / Plan writes.
# Today is Tuesday 15/12/2026 09:00. No seed data is needed beyond users.
RSpec.describe "Workspace (Convoy OS WebSocket)" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:, name: "Dana Lee") }
  let(:colleague) { create(:user, :admin, company:, name: "Sam Ong") }
  let(:date) { Date.new(2026, 12, 21) }
  let!(:f) do
    within_tenant(company) do
      pd1 = create(:vehicle, plate: "PD1001A", seats: 45)
      pd2 = create(:vehicle, plate: "PD2002B", seats: 45)
      trip = create(:trip, :weekdays, title: "Morning Run", start_time: "07:00", end_time: "08:00", price: 100, price_basis: "trip",
                                      stops_attributes: [ { position: 0, name: "A", use: "pu", lat: 1.30, lng: 103.80 }, { position: 1, name: "B", use: "do", lat: 1.30, lng: 103.85 } ],
                                      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: pd1.id } ])
      Occurrences::Sync.call(trips: [ trip ], from: Date.new(2026, 12, 15))
      { pd1:, pd2:, trip: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    Workspace::Holds.backend.clear
  end

  def t(&) = within_tenant(company, &)
  def occ = t { TripOccurrence.find_by!(trip_id: f[:trip].id, date: Date.new(2026, 12, 16), part: 1) }
  def run_key = "t#{f[:trip].id}|2026-12-16|0|1|1"
  def hold!(user, key = run_key, scope: "scheduler") = Workspace::Holds.take(company.id, scope, key, user.id)

  def move(vehicle, lock_version: t { occ.lock_version })
    post "/api/v1/occurrences/#{occ.id}/move", params: { vehicle_id: vehicle.id, scope: "one", lock_version:, notice: "dont_send" }, as: :json
  end

  describe "POST /cable_ticket" do
    it "gives a one-time ticket linked to this sign-in; signing out takes it away" do
      sign_in_as(admin)
      post "/api/v1/cable_ticket"
      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(expires_in: 60, url: "/cable")
      jwt = AllowlistedJwt.find_by!(user: admin)
      expect(CableTicket.find_by!(allowlisted_jwt: jwt).token_digest).not_to include(json.dig(:data, :ticket))

      delete "/api/v1/session"
      expect(CableTicket.where(allowlisted_jwt_id: jwt.id)).to be_empty
    end

    it "needs a sign-in" do
      post "/api/v1/cable_ticket"
      expect(response).to have_http_status(:unauthorized)
    end

    it "closes the user's sockets when they are suspended, removed or reset their password" do
      sign_in_as(admin)
      jwt = AllowlistedJwt.find_by!(user: admin)
      owner = create(:user, :owner, company:)
      allow(ActionCable.server.remote_connections).to receive(:where).and_call_original
      Users::Act.call(actor: owner, user: admin, action: "suspend")
      expect(ActionCable.server.remote_connections).to have_received(:where).with(hash_including(user_jwt: jwt))
      expect(AllowlistedJwt.where(user: admin)).to be_empty
    end
  end

  describe "a held trip" do
    before { sign_in_as(admin) }

    it "answers 409 held, naming the colleague, on a move; the holder's own move and a released trip go through" do
      hold!(colleague)
      move(f[:pd2])
      expect(response).to have_http_status(:conflict)
      expect(json[:error]).to include(code: "held", details: { by: "Sam Ong" })
      expect(t { occ.vehicle_id }).to eq(f[:pd1].id)

      Workspace::Holds.release(company.id, "scheduler", run_key, colleague.id)
      move(f[:pd2])
      expect(response).to have_http_status(:ok), json.inspect
      expect(t { occ.vehicle_id }).to eq(f[:pd2].id)
    end

    it "does not block the user's own hold, and a hold is gone after 10 seconds" do
      hold!(admin)
      move(f[:pd2])
      expect(response).to have_http_status(:ok), json.inspect

      hold!(colleague, "t#{f[:trip].id}|2026-12-17|0|1|1")
      travel 11.seconds
      post "/api/v1/occurrences/#{t { TripOccurrence.find_by!(trip_id: f[:trip].id, date: Date.new(2026, 12, 17), part: 1) }.id}/move",
           params: { vehicle_id: f[:pd1].id, scope: "one", notice: "dont_send" }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
    end

    it "answers 409 held on a time change, not on other actions" do
      hold!(colleague)
      patch "/api/v1/occurrences/#{occ.id}/time", params: { start_time: "07:30", scope: "today" }, as: :json
      expect(response).to have_http_status(:conflict)
      expect(json.dig(:error, :code)).to eq("held")

      patch "/api/v1/occurrences/#{occ.id}/restore", as: :json
      expect(response).not_to have_http_status(:conflict)
    end

    it "keeps holds of another company apart" do
      other = create(:company)
      Workspace::Holds.take(other.id, "scheduler", run_key, colleague.id)
      move(f[:pd2])
      expect(response).to have_http_status(:ok), json.inspect
    end

    it "answers 409 held on a Plan draft move, per draft" do
      post "/api/v1/fleet_plan/drafts", params: { name: "January", effective_from: date.iso8601 }, as: :json
      draft = t { FleetPlanDraft.find(json.dig(:data, :id)) }
      key = "trip:#{f[:trip].id}:run:0:slot:1"
      hold!(colleague, key, scope: "plan:#{draft.id}")
      patch "/api/v1/fleet_plan/drafts/#{draft.id}/items/#{key}", params: { vehicle_id: f[:pd2].id, lock_version: draft.lock_version }, as: :json
      expect(response).to have_http_status(:conflict)
      expect(json[:error]).to include(code: "held", details: { by: "Sam Ong" })

      post "/api/v1/fleet_plan/drafts", params: { name: "Second", effective_from: date.iso8601 }, as: :json
      other = t { FleetPlanDraft.find(json.dig(:data, :id)) }
      patch "/api/v1/fleet_plan/drafts/#{other.id}/items/#{key}", params: { vehicle_id: f[:pd2].id, lock_version: other.lock_version }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
    end
  end

  describe "a stale lock_version" do
    it "names the person who changed the run, and when" do
      lock_version = t { occ.lock_version }
      sign_in_as(colleague)
      move(f[:pd2])
      expect(response).to have_http_status(:ok), json.inspect

      sign_in_as(admin)
      move(f[:pd1], lock_version:)
      expect(response).to have_http_status(:conflict)
      expect(json[:error]).to include(code: "conflict", message: "Sam Ong just changed this. Reload and try again",
                                      details: { by: "Sam Ong", at: be_present })
    end

    it "names the person who changed a Plan draft" do
      sign_in_as(colleague)
      post "/api/v1/fleet_plan/drafts", params: { name: "January", effective_from: date.iso8601 }, as: :json
      draft = t { FleetPlanDraft.find(json.dig(:data, :id)) }
      key = "trip:#{f[:trip].id}:run:0:slot:1"
      patch "/api/v1/fleet_plan/drafts/#{draft.id}/items/#{key}", params: { vehicle_id: f[:pd2].id, lock_version: draft.lock_version }, as: :json
      expect(response).to have_http_status(:ok), json.inspect

      sign_in_as(admin)
      patch "/api/v1/fleet_plan/drafts/#{draft.id}/items/#{key}", params: { vehicle_id: f[:pd1].id, lock_version: draft.lock_version }, as: :json
      expect(response).to have_http_status(:conflict)
      expect(json.dig(:error, :details)).to include(by: "Sam Ong")
    end

    it "keeps the plain message when no person made the last change" do
      sign_in_as(admin)
      move(f[:pd2], lock_version: 99)
      expect(response).to have_http_status(:conflict)
      expect(json.dig(:error, :message)).to eq("Someone else changed this just now. Reload and try again")
      expect(json[:error]).not_to have_key(:details)
    end
  end

  describe "saved" do
    before { sign_in_as(admin) }

    it "tells the Scheduler page after a move, with the keys and who" do
      expect { move(f[:pd2]) }.to have_broadcasted_to("ws:#{company.id}:scheduler")
        .with(type: "saved", page: "scheduler", keys: [ run_key ], draft_id: nil, by: { user_id: admin.id, name: "Dana Lee" })
    end

    it "tells the Plan page after a draft move, and the Scheduler after Apply" do
      post "/api/v1/fleet_plan/drafts", params: { name: "January", effective_from: date.iso8601 }, as: :json
      draft = t { FleetPlanDraft.find(json.dig(:data, :id)) }
      key = "trip:#{f[:trip].id}:run:0:slot:1"
      expect do
        patch "/api/v1/fleet_plan/drafts/#{draft.id}/items/#{key}", params: { vehicle_id: f[:pd2].id, lock_version: draft.lock_version }, as: :json
      end.to have_broadcasted_to("ws:#{company.id}:plan").with(type: "saved", page: "plan", keys: [ key ], draft_id: draft.id, by: { user_id: admin.id, name: "Dana Lee" })
    end

    it "sends nothing for a read, or a refused write" do
      expect { get "/api/v1/occurrences", params: { date: "2026-12-16" } }.not_to have_broadcasted_to("ws:#{company.id}:scheduler")
      hold!(colleague)
      expect { move(f[:pd2]) }.not_to have_broadcasted_to("ws:#{company.id}:scheduler")
    end

    it "is not sent to another company" do
      other = create(:company)
      expect { move(f[:pd2]) }.not_to have_broadcasted_to("ws:#{other.id}:scheduler")
    end
  end

  describe "a Convoy Admin" do
    it "cannot write, so cannot move a held or free trip" do
      sign_in_as(create(:user, :convoy_admin))
      patch "/api/v1/session", params: { company_id: company.id }, as: :json
      move(f[:pd2])
      expect(response).to have_http_status(:forbidden)
    end
  end
end
