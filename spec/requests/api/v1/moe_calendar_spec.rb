require "rails_helper"

# V8-C4 / R5: the built-in MOE School Calendar is one calendars row with no company, read by every company (listed first,
# picked on trips / schools / clients, never changed by a company, Make a Copy), kept by Convoy Admin under
# /admin/calendars/moe/days; it is the only source of MOE dates (copy and Set Up School Bus read it).
RSpec.describe "MOE School Calendar (built in)" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let(:other) { create(:company) }
  let(:moe) { Calendar.moe }

  # The built-in rows outside any company (platform data).
  def platform(&) = ActsAsTenant.without_tenant(&)

  def trip_on(co, **attrs)
    within_tenant(co) { create(:trip, :weekdays, starts_on: Date.new(2027, 3, 8), calendar_id: moe.id, **attrs) }
  end

  def run_dates(co, trip, from, to)
    within_tenant(co) do
      trip = Trip.includes(*Occurrences::Sync::TRIP_INCLUDES).find(trip.id)
      Occurrences::Generator.new(context: Calendars::Context.for(co, from:, to:), fleet: Occurrences::Fleet.new).rows(trip, from, to).reject(&:skip_reason).map(&:date)
    end
  end

  it "has the 2027 terms and holidays MOE announced (seeded from the yml)" do
    terms = platform { moe.term_days.to_a }.map { [ it.label, it.starts_on.iso8601, it.ends_on.iso8601 ] }.select { it[1].start_with?("2027") }
    expect(terms).to eq([ [ "Term 1", "2027-01-04", "2027-03-12" ], [ "Term 2", "2027-03-22", "2027-05-28" ],
                          [ "Term 3", "2027-06-28", "2027-09-03" ], [ "Term 4", "2027-09-13", "2027-11-19" ] ])
    expect(platform { moe.days.hol.map(&:starts_on) }).to include(Date.new(2027, 2, 9), Date.new(2027, 5, 3))
    expect([ moe.company_id, moe.built_in, moe.key, moe.kind ]).to eq([ nil, true, "moe", "school" ])
    expect { Calendar.sync_moe! }.not_to(change { platform { CalendarDay.count } })
  end

  it "is listed first for every company, read only, with its terms and years" do
    within_tenant(company) { create(:calendar, name: "Alpha Office", kind: :general) }
    [ company, other ].each do |co|
      sign_in_as(create(:user, company: co, permissions: %w[vehicles]))
      get api_v1_calendars_path
      expect(json[:data].first).to include(id: moe.id, name: "MOE School Calendar", built_in: true, key: "moe", can_edit: false,
                                           years_known: [ 2026, 2027 ], trips_count: 0)
      expect(json[:data].first[:terms].size).to eq(8)
    end
    expect(json[:data].pluck(:name)).not_to include("Alpha Office")

    get api_v1_calendar_path(moe), params: { year: 2027 }
    expect(json.dig(:data, :days).pluck(:kind).uniq).to eq([ "hol" ])
    expect(json.dig(:data, :days).first).to include(starts_on: "2027-02-09", label: "Chinese New Year Off-in-Lieu")

    patch api_v1_calendar_path(moe), params: { calendar: { name: "Mine" } }, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(json[:error]).to include(code: "calendar_built_in", message: Calendar.built_in_message)
    delete api_v1_calendar_path(moe)
    expect(response).to have_http_status(:forbidden)
    post api_v1_calendar_days_path(moe), params: { calendar_day: { kind: "ns", starts_on: "2027-04-01" } }, as: :json
    expect(response).to have_http_status(:forbidden)
    delete api_v1_calendar_day_path(moe, platform { moe.days.first })
    expect(response).to have_http_status(:forbidden)
    expect(moe.reload.name).to eq("MOE School Calendar")
  end

  it "is used by the trips of two companies: their runs skip its holidays, and its trips are counted per company" do
    a = trip_on(company)
    b = trip_on(other, title: "Other co run")
    from = Date.new(2027, 3, 8)
    to = Date.new(2027, 3, 26)
    expected = (from..to).select { it.on_weekday? && !it.between?(Date.new(2027, 3, 13), Date.new(2027, 3, 21)) }
    expect(run_dates(company, a, from, to)).to eq(expected)
    expect(run_dates(other, b, from, to)).to eq(expected)

    sign_in_as(create(:user, company:))
    get api_v1_calendars_path
    expect(json[:data].first).to include(id: moe.id, trips_count: 1)
    get trips_api_v1_calendar_path(moe), params: { year: 2027 }
    expect(json[:data].size).to eq(1)
    expect(json[:data].first[:runs_skipped]).to be > 30
  end

  it "can be a school's calendar on a School Run and a client's school calendar" do
    user = within_tenant(company) { create(:user, company:, permissions: %w[vehicles finance]) }
    within_tenant(company) do
      own = create(:calendar, kind: :school, name: "Own School")
      a = create(:client, name: "School A")
      b = create(:client, name: "School B")
      trip = Trips::Save.call(trip: Trip.new, user:, attributes: {
        kind: "school_run", direction: "home", starts_on: "2027-03-08", days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: "2027-03-31",
        price: 200, price_basis: "trip",
        schools: [ { client_id: a.id, calendar_id: moe.id }, { client_id: b.id, calendar_id: own.id } ],
        payer_split_by: "amount", payers: [ { client_id: a.id, share_value: 120 }, { client_id: b.id, share_value: 80 } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type, seats: 13).id, count: 1 } ],
        stops_attributes: [ { position: 0, name: "School A", use: "pu", scheduled_time: "13:40", school_client_id: a.id },
                            { position: 1, name: "Home", use: "do", scheduled_time: "14:30" } ]
      }).trip
      expect(trip.school_parties.map(&:calendar_id)).to contain_exactly(moe.id, own.id)
      School.create!(name: "St. Stephen's School", short_name: "SSS")
    end

    sign_in_as(user)
    school = within_tenant(company) { School.find_by!(name: "St. Stephen's School") }
    post api_v1_clients_path, params: { client: { name: "Bright Steps", kind: "company", school_id: school.id, school_calendar_id: moe.id } }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    expect(json.dig(:data, :school_calendar)).to eq(id: moe.id, name: "MOE School Calendar")
  end

  it "makes a copy of its days (not its terms) that the company can change, by start_from moe or its id" do
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    post api_v1_calendars_path, params: { calendar: { name: "Bedok Green", kind: "school" }, start_from: "moe" }, as: :json
    expect(response).to have_http_status(:created)
    expect(json[:data]).to include(built_in: false, can_edit: true, terms: [])
    expect(json.dig(:data, :days).size).to eq(platform { moe.days.hol.count })

    post api_v1_calendars_path, params: { calendar: { name: "Bedok Green 2", kind: "school" }, start_from: moe.id.to_s }, as: :json
    expect(response).to have_http_status(:created)
    expect(json.dig(:data, :days).size).to eq(platform { moe.days.hol.count })
    post api_v1_calendar_days_path(json.dig(:data, :id)), params: { calendar_day: { kind: "ns", starts_on: "2027-01-15" } }, as: :json
    expect(response).to have_http_status(:created)
    expect(platform { moe.days.ns.count }).to eq(0)
  end

  describe "Convoy Admin" do
    before { sign_in_as(create(:user, :convoy_admin)) }

    it "adds a year (terms + holidays), changes and removes days; every reader sees it at once" do
      post api_v1_admin_moe_calendar_days_path, params: { calendar_day: { kind: "term", starts_on: "2028-01-03", ends_on: "2028-03-10" } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      [ [ "2028-01-03", "2028-03-10" ], [ "2028-03-20", "2028-05-26" ], [ "2028-06-26", "2028-09-01" ], [ "2028-09-11", "2028-11-17" ] ].each_with_index do |(f, t), i|
        post api_v1_admin_moe_calendar_days_path, params: { calendar_day: { kind: "term", starts_on: f, ends_on: t, label: "Term #{i + 1}" } }, as: :json
        expect(response).to have_http_status(:created), json.inspect
      end
      post api_v1_admin_moe_calendar_days_path, params: { calendar_day: { kind: "hol", starts_on: "2028-03-11", ends_on: "2028-03-19", label: "March Holidays" } }, as: :json
      day_id = json.dig(:data, :id)
      patch api_v1_admin_moe_calendar_day_path(day_id), params: { calendar_day: { label: "March School Holidays" } }, as: :json
      expect(json[:data]).to include(label: "March School Holidays", kind_name: "School Holiday")

      get api_v1_admin_moe_calendar_days_path, params: { year: 2028 }
      expect(json[:data]).to include(built_in: true, years_known: [ 2026, 2027, 2028 ])
      expect(json.dig(:data, :days).pluck(:label)).to eq([ "March School Holidays" ])

      # R5: Set Up School Bus and Make a Copy read the row (no yml at run time).
      within_tenant(company) do
        expect(SchoolSetup::Moe.calendar(2028)[:terms].first).to eq(starts_on: Date.new(2028, 1, 3), ends_on: Date.new(2028, 3, 10))
        expect(SchoolSetup::Moe.years(Date.new(2027, 10, 1))).to eq([ 2027, 2028 ])
        copy = create(:calendar, kind: :school)
        copy.apply_moe_preset!
        expect(copy.days.map(&:label)).to include("March School Holidays")
      end

      delete api_v1_admin_moe_calendar_day_path(day_id)
      expect(response).to have_http_status(:no_content)
      expect(platform { moe.days.where(id: day_id).count }).to eq(0)
    end

    it "re-syncs the runs of every company that follows it, one job each" do
      trip_on(company)
      trip_on(other)
      within_tenant(company) { create(:trip, :weekdays) } # not on MOE
      travel_to Time.zone.local(2027, 1, 4, 9) do
        expect {
          post api_v1_admin_moe_calendar_days_path, params: { calendar_day: { kind: "ns", starts_on: "2027-04-07", label: "Exam Day" } }, as: :json
        }.to have_enqueued_job(OccurrenceSyncJob).exactly(2).times
        expect(response).to have_http_status(:created)
      end
    end

    it "is Convoy Admin only" do
      sign_in_as(create(:user, :admin, company:))
      get api_v1_admin_moe_calendar_days_path
      expect(response).to have_http_status(:forbidden)
      post api_v1_admin_moe_calendar_days_path, params: { calendar_day: { kind: "ns", starts_on: "2027-04-07" } }, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end
end
