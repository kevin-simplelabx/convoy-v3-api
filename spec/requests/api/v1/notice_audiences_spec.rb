require "rails_helper"

# Notices: who a notice can go to depends on what it is for (V5-B3, decisions Q7): the Send To options per trip kind / School
# Routes, refusals (not offered, not available yet, Dry Run), and what each audience gets when the notice goes out (app
# delivery or recorded only, with the push / SMS send rows). Today is Monday 02/11/2026 07:00.
RSpec.describe "Notice audiences (V5-B3)" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      client = create(:client, name: "Google")
      trip = lambda do |kind, **attrs|
        create(:trip, client:, title: "#{kind} trip", start_time: "08:00", end_time: "09:00").tap do |t|
          t.update_columns(kind:, **attrs) # rubocop:disable Rails/SkipsModelValidations
        end
      end
      school_run = trip.("school_run", contractor_contact_phone: "+65 6345 6789")
      stop = school_run.stops.first
      stop.students.create!(company_id: company.id, name: "Ethan", phone: "+65 9188 2045", phone2: "+65 9177 3301")
      stop.students.create!(company_id: company.id, name: "Lucas", phone: "+65 9188 2045") # same parent: counted once
      { shuttle: trip.("corporate_shuttle"), school_run:, ad_hoc: trip.("ad_hoc", requestor_phone: "+65 8123 4567", guest_phone: "+65 8765 4321", guest_is_requestor: false),
        dry: trip.("dry_run"), school: School.create!(name: "St. Stephen's School") }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 7, 0)
    sign_in_as(user)
  end

  def audiences(**params)
    get(audiences_api_v1_notices_path, params:)
    expect(response).to have_http_status(:ok), response.body
    json[:data]
  end

  def send_notice(audiences:, channels: %w[banner], trip: nil, school: nil)
    target = school ? { audience: "school", school_id: school.id } : { trip_id: trip.id }
    post api_v1_notices_path, params: { notice: { **target, audiences:, channels:, message: "Road works today" }, period_minutes: 30 }, as: :json
  end

  it "lists who a notice can go to for each trip kind and for School Routes, with the default" do
    expect(audiences).to include(group: nil, options: [], default: [], hint: "Pick a trip first. Who a notice can go to depends on the trip type.")

    shuttle = audiences(trip_id: f[:shuttle].id)
    expect(shuttle).to include(group: "shuttle", default: %w[riders], hint: "Who it can go to depends on the trip type (Corporate Shuttle)")
    expect(shuttle[:options].pluck(:key, :label, :delivery, :available)).to eq([ [ "riders", "Riders", "app", true ], [ "client", "Client Users", "later", false ] ])

    expect(audiences(trip_id: f[:school_run].id)[:options].pluck(:key, :label, :delivery))
      .to eq([ [ "parents", "Parents on the Name List", "recorded" ], [ "client", "Main Contractor", "recorded" ] ])
    ad_hoc = audiences(trip_id: f[:ad_hoc].id)
    expect(ad_hoc[:options].pluck(:key, :label, :delivery)).to eq([ [ "contact", "Trip Contact", "recorded" ], [ "riders", "Passengers", "app" ], [ "client", "Client Users", "later" ] ])
    expect(ad_hoc[:default]).to eq(%w[contact])

    school = audiences(school_id: f[:school].id)
    expect(school[:options].pluck(:key, :label, :available)).to eq([ [ "parents", "Parents", true ], [ "kids", "Students", true ], [ "school", "School Staff", false ] ])
    expect(school[:default]).to eq(%w[parents])

    expect(audiences(trip_id: f[:dry].id)).to include(group: "dry_run", options: [], default: [])
  end

  it "refuses an audience the trip kind does not offer, one not available yet, a Dry Run trip, and an empty list" do
    send_notice(trip: f[:shuttle], audiences: %w[parents])
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "audience_not_allowed", message: "Parents can't get a notice for a Corporate Shuttle",
                                    details: { audience: "parents", allowed: %w[riders] })

    send_notice(trip: f[:shuttle], audiences: %w[riders client])
    expect(json[:error]).to include(code: "not_available_yet", message: "Client Users is not available yet")
    send_notice(trip: f[:school_run], audiences: %w[riders])
    expect(json.dig(:error, :code)).to eq("audience_not_allowed")
    send_notice(school: f[:school], audiences: %w[parents school])
    expect(json.dig(:error, :code)).to eq("not_available_yet")
    send_notice(school: f[:school], audiences: %w[contact])
    expect(json.dig(:error, :message)).to eq("Trip Contact can't get a notice for School Bus routes")
    send_notice(trip: f[:dry], audiences: %w[contact])
    expect(json[:error]).to include(code: "dry_run", message: "A Dry Run trip can't have a notice")
    send_notice(trip: f[:ad_hoc], audiences: [])
    expect(json.dig(:error, :message)).to eq("Pick who the notice is for")
    send_notice(trip: f[:ad_hoc], audiences: %w[contact], channels: [])
    expect(json.dig(:error, :message)).to eq("Pick at least one delivery channel")
    expect(within_tenant(company) { Notice.count }).to eq(0)
  end

  it "records Name List parents and the Main Contractor with phone counts, and returns the audiences in words" do
    send_notice(trip: f[:school_run], audiences: %w[parents client], channels: %w[sms push])
    expect(response).to have_http_status(:created), response.body
    d = json[:data]
    expect(d).to include(audiences: %w[parents client], channels: %w[sms push], audience_names: [ "Parents", "Client" ], state: "active")
    expect(d[:sent].map { it.slice(:channel, :audience, :delivered, :recipients) }).to eq([
      { channel: "sms", audience: "parents", delivered: false, recipients: 2 }, { channel: "sms", audience: "client", delivered: false, recipients: 1 },
      { channel: "push", audience: "parents", delivered: false, recipients: 2 }, { channel: "push", audience: "client", delivered: false, recipients: 1 }
    ])
    expect(within_tenant(company) { Notice.last.app_sent_at }).to be_present
  end

  it "sends Passengers an inbox alert that opens their booking, and records the Trip Contact" do
    account = create(:app_account)
    booking = instance_double(Booking, id: 77)
    allow_any_instance_of(Trip).to receive(:booking_trip).and_return(instance_double(BookingTrip, booking:)) # rubocop:disable RSpec/AnyInstance
    allow(ConvoyApp::Alerts::Bookings).to receive(:new).with(booking:, kind: "notice").and_return(instance_double(ConvoyApp::Alerts::Bookings, accounts: [ account.id ]))

    send_notice(trip: f[:ad_hoc], audiences: %w[contact riders], channels: %w[banner push])
    expect(response).to have_http_status(:created), response.body
    expect(json.dig(:data, :sent).map { it.slice(:audience, :delivered, :recipients) })
      .to eq([ { audience: "contact", delivered: false, recipients: 2 }, { audience: "riders", delivered: true, recipients: 1 } ])
    alert = account.notifications.sole
    expect(alert).to have_attributes(kind: "trip_notice", title: "Notice · ad_hoc trip", target: "booking", target_id: 77, trip_id: f[:ad_hoc].id,
                                     body: "Road works today", banner_until: Time.current + 30.minutes)
  end

  it "pushes the phones only when Push is ticked: a Banner only notice stays in the inbox" do
    account = create(:app_account)
    booking = instance_double(Booking, id: 77)
    allow_any_instance_of(Trip).to receive(:booking_trip).and_return(instance_double(BookingTrip, booking:)) # rubocop:disable RSpec/AnyInstance
    allow(ConvoyApp::Alerts::Bookings).to receive(:new).with(booking:, kind: "notice").and_return(instance_double(ConvoyApp::Alerts::Bookings, accounts: [ account.id ]))
    allow(Push).to receive(:later)

    send_notice(trip: f[:ad_hoc], audiences: %w[riders], channels: %w[banner])
    expect(response).to have_http_status(:created), response.body
    expect(account.notifications.count).to eq(1)
    expect(Push).not_to have_received(:later).with("app", anything)

    send_notice(trip: f[:ad_hoc], audiences: %w[riders], channels: %w[push])
    expect(account.notifications.count).to eq(2)
    expect(Push).to have_received(:later).with("app", [ account.notifications.order(:id).last.id ]).once
  end

  it "does not send a scheduled notice until it starts, and a duplicate is checked again" do
    post api_v1_notices_path, params: { notice: { trip_id: f[:shuttle].id, audiences: %w[riders], channels: %w[push], message: "Later",
                                                  starts_at: "2026-11-02T10:00", ends_at: "2026-11-02T11:00" }, start: "at" }, as: :json
    expect(json[:data]).to include(state: "scheduled", sent: [])
    id = json.dig(:data, :id)

    within_tenant(company) { f[:shuttle].update_columns(kind: "school_run") } # rubocop:disable Rails/SkipsModelValidations
    post duplicate_api_v1_notice_path(id), as: :json
    expect(json.dig(:error, :code)).to eq("audience_not_allowed")
  end
end
