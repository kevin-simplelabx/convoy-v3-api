require "rails_helper"

# Convoy OS WebSocket (V4-C3): who may subscribe (own company only), presence, hold / release, saved, and closing when the
# sign-in ends. No seed data is needed beyond users.
RSpec.describe WorkspaceChannel do
  let(:company) { create(:company) }
  let(:other_company) { create(:company) }
  let(:user) { create(:user, :admin, company:, name: "Dana Lee") }
  let(:colleague) { create(:user, :admin, company:, name: "Sam Ong") }
  let(:jwt) { Auth::IssueToken.call(user:, name: "spec").last }
  let(:stream) { "ws:#{company.id}:scheduler" }

  before { Workspace::Holds.backend.clear }

  def connect_as(who, jwt: Auth::IssueToken.call(user: who, name: "spec").last)
    stub_connection(driver_jwt: nil, app_jwt: nil, child_session: nil, user_jwt: jwt)
  end

  def draft_in(co) = ActsAsTenant.with_tenant(co) { FleetPlanDraft.create!(name: "Jan", effective_from: Date.new(2026, 12, 21)) }

  def open_page(page = "scheduler")
    connect_as(user, jwt:)
    subscribe(page:)
  end

  describe "subscribing" do
    it "streams the user's own company and page, and tells the new tab who it is" do
      open_page
      expect(subscription).to be_confirmed
      expect(subscription).to have_stream_from(stream)
      expect(transmissions.last).to include("type" => "ready", "can_hold" => true, "user" => include("user_id" => user.id, "name" => "Dana Lee"))
    end

    it "asks the others to send their presence again" do
      expect { open_page }.to have_broadcasted_to(stream).with(type: "sync")
    end

    it "never takes the company from the browser" do
      connect_as(user, jwt:)
      subscribe(page: "scheduler", company_id: other_company.id)
      expect(subscription).to have_stream_from("ws:#{company.id}:scheduler")
      expect(subscription).not_to have_stream_from("ws:#{other_company.id}:scheduler")
    end

    it "refuses an unknown page, no sign-in, and a Driver app socket" do
      connect_as(user, jwt:)
      subscribe(page: "finance")
      expect(subscription).to be_rejected

      stub_connection(driver_jwt: nil, app_jwt: nil, child_session: nil, user_jwt: nil)
      subscribe(page: "scheduler")
      expect(subscription).to be_rejected
    end

    it "gives a Convoy Admin the company picked for the sign-in, to watch only" do
      admin = create(:user, :convoy_admin)
      admin_jwt = Auth::IssueToken.call(user: admin, name: "spec").last
      connect_as(admin, jwt: admin_jwt)
      subscribe(page: "scheduler")
      expect(subscription).to be_rejected # no company picked yet

      admin_jwt.update!(company:)
      subscribe(page: "plan")
      expect(subscription).to have_stream_from("ws:#{company.id}:plan")
      expect(transmissions.last).to include("can_hold" => false)

      expect { perform(:hold, key: "t1|2026-12-15|0|1|1") }.not_to have_broadcasted_to("ws:#{company.id}:plan")
      expect(Workspace::Holds.holder(company.id, "scheduler", "t1|2026-12-15|0|1|1")).to be_nil
    end
  end

  describe "presence" do
    before { open_page }

    it "sends the person's own name and colour with cleaned fields, and ignores the identity the browser claims" do
      expect do
        perform(:presence, user_id: 999, name: "Boss", date: "2026-12-15", view: "day", editing: true, dragging_key: "t1|2026-12-15|0|1|1", scroll: { x: 40, y: "9" },
                           plan: { draft_id: 7, date: "nope" }, junk: "x")
      end.to have_broadcasted_to(stream).with(
        hash_including("type" => "presence", "user_id" => user.id, "name" => "Dana Lee", "color" => Workspace.color(user.id), "page" => "scheduler",
                       "date" => "2026-12-15", "view" => "day", "editing" => true, "dragging_key" => "t1|2026-12-15|0|1|1",
                       "scroll" => { "x" => 40, "y" => 9 }, "plan" => { "draft_id" => 7, "date" => nil })
      )
    end

    it "drops a bad dragging key and answers at most twice a second" do
      expect { perform(:presence, dragging_key: "<script>") }.to have_broadcasted_to(stream).with(hash_including("dragging_key" => nil))
      expect { perform(:presence, date: "2026-12-16") }.not_to have_broadcasted_to(stream)
      travel 2.seconds
      expect { perform(:presence, date: "2026-12-16") }.to have_broadcasted_to(stream).with(hash_including("date" => "2026-12-16"))
    end

    it "says bye when asked and when the tab closes, and frees its holds" do
      key = "t1|2026-12-15|0|1|1"
      perform(:hold, key:)
      expect { perform(:bye) }.to have_broadcasted_to(stream).with(hash_including("type" => "bye"))
      expect { unsubscribe }.to have_broadcasted_to(stream).with(hash_including("type" => "release", "key" => key, "draft_id" => nil, "tab" => a_string_matching(/\A\h{8}\z/)))
      expect(Workspace::Holds.holder(company.id, "scheduler", key)).to be_nil
    end
  end

  describe "hold / release" do
    let(:key) { "t1|2026-12-15|0|1|1" }

    before { open_page }

    it "holds a key for the user and tells the others; release frees it" do
      expect { perform(:hold, key:) }.to have_broadcasted_to(stream).with(hash_including("type" => "hold", "key" => key, "tab" => a_string_matching(/\A\h{8}\z/), "by" => hash_including("name" => "Dana Lee")))
      expect(Workspace::Holds.holder(company.id, "scheduler", key)).to eq(user.id)

      expect { perform(:release, key:) }.to have_broadcasted_to(stream).with(hash_including("type" => "release", "key" => key, "draft_id" => nil, "tab" => a_string_matching(/\A\h{8}\z/)))
      expect(Workspace::Holds.holder(company.id, "scheduler", key)).to be_nil
    end

    it "expires after 10 seconds without a refresh" do
      perform(:hold, key:)
      travel 11.seconds
      expect(Workspace::Holds.holder(company.id, "scheduler", key)).to be_nil
    end

    it "denies a key someone else holds, and cannot release it" do
      Workspace::Holds.take(company.id, "scheduler", key, colleague.id)
      perform(:hold, key:)
      expect(transmissions.last).to include("type" => "hold_denied", "key" => key, "by" => { "name" => "Sam Ong" })
      perform(:release, key:)
      expect(Workspace::Holds.holder(company.id, "scheduler", key)).to eq(colleague.id)
    end

    it "keeps holds of two companies apart" do
      Workspace::Holds.take(other_company.id, "scheduler", key, colleague.id)
      perform(:hold, key:)
      expect(Workspace::Holds.holder(company.id, "scheduler", key)).to eq(user.id)
    end

    it "ignores a bad key and more than 20 holds at once" do
      expect { perform(:hold, key: "a b") }.not_to have_broadcasted_to(stream)
      21.times { |i| perform(:hold, key: "t#{i}|2026-12-15|0|1|1") }
      expect(Workspace::Holds.holder(company.id, "scheduler", "t20|2026-12-15|0|1|1")).to be_nil
    end

    it "holds Plan items per draft, only of a draft in the company" do
      draft = draft_in(company)
      foreign = draft_in(other_company)
      subscribe(page: "plan")
      perform(:hold, key: "trip:5:run:0:slot:1", draft_id: draft.id)
      expect(Workspace::Holds.holder(company.id, "plan:#{draft.id}", "trip:5:run:0:slot:1")).to eq(user.id)

      perform(:hold, key: "trip:6:run:0:slot:1", draft_id: foreign.id)
      expect(Workspace::Holds.holder(company.id, "plan:#{foreign.id}", "trip:6:run:0:slot:1")).to be_nil
    end
  end

  describe "when the sign-in ends" do
    let(:closed) { [] }

    before do
      open_page
      list = closed
      connection.define_singleton_method(:close) { |**opts| list << opts } # the test stub has no socket to close
    end

    it "closes the socket at the next check once the sign-in is gone, the user is suspended, or the company changed" do
      subscription.send(:check_access)
      expect(closed).to eq([])

      jwt.destroy!
      subscription.send(:check_access)
      expect(closed).to eq([ { reason: "unauthorized", reconnect: false } ])
    end

    it "closes for a suspended user" do
      user.suspended!
      subscription.send(:check_access)
      expect(closed.size).to eq(1)
    end

    it "closes for a Convoy Admin whose company changed, and the switch itself disconnects the old socket" do
      admin_jwt = Auth::IssueToken.call(user: create(:user, :convoy_admin), name: "spec").last
      admin_jwt.update!(company:)
      connect_as(nil, jwt: admin_jwt)
      subscribe(page: "scheduler")
      list = closed
      connection.define_singleton_method(:close) { |**opts| list << opts }
      subscription.send(:check_access)
      expect(closed).to eq([])

      allow(ActionCable.server.remote_connections).to receive(:where).and_call_original
      admin_jwt.update!(company: other_company)
      expect(ActionCable.server.remote_connections).to have_received(:where).with(hash_including(user_jwt: admin_jwt))
      subscription.send(:check_access)
      expect(closed.size).to eq(1)
    end

    it "disconnects at once on sign out (the remote connection of this sign-in)" do
      allow(ActionCable.server.remote_connections).to receive(:where).and_call_original
      jwt.destroy!
      expect(ActionCable.server.remote_connections).to have_received(:where).with({ driver_jwt: nil, app_jwt: nil, child_session: nil, user_jwt: jwt })
    end
  end
end
