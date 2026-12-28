require "rails_helper"

# V8-E1 Fill with Convoy AI: one read, a trip request or a route list. Two calls: kind first, then the matching reader.
RSpec.describe Ai::Readers::TripFill, :tenant do
  let!(:van) { create(:vehicle_type, key: "van", name: "Minibus", seats: 13) }

  let(:trip_request) do
    { is_trip: true, client: "", client_raw: "Apex Events", contact: { name: "Mr Tan", phone: "91234567", email: "", org: "" }, notes: "",
      trips: [ { type: "adhoc", date: "2026-12-29", time: "08:00", return_time: "", hours: 0, direction: "arr", terminal: "", flight: "",
                 flight_time: "", pickup: "Marina Bay Sands", stops: [], dropoff: "Changi Airport T3", pax: 10, bags: 0,
                 luggage: { cabin: 0, medium: 0, large: 0, xl: 0, oversized: 0 }, vehicles: [ { type: "van", n: 1 } ], guest_name: "",
                 guest_phone: "", signboard: "", label: "", price: 0, price_for: "trip", mg_fee: 0, notes: "" } ],
      assume: [], miss: [] }
  end
  let(:route_list) do
    { is_route_list: true, label: "AM 13", session: "am", school: "Red Swastika School", school_address: "", start_date: "2027-01-04",
      arrive_by: "07:20", leave_by: "", notes: "",
      rows: [ { name: "Lim Jia Hui", class_name: "P3", address: "Blk 443A Bedok North", postal: "461443", time: "06:40", point: "",
                parent_name: "", phone: "91234567", phone2: "", note: "" } ] }
  end

  # kind is the first answer; the second answer is the matching reader's own reply.
  def read(kind, answer = nil, **options)
    fake_claude.reply = [ { kind: }, answer ].compact
    described_class.read(text: "msg", options:).first
  end

  def prompt(index = -1) = fake_claude.requests[index][:messages].first[:content].last[:text]

  it "asks for the kind alone first, with a tiny schema" do
    read("trip_request", trip_request)
    schema = fake_claude.requests.first.dig(:output_config, :format, :schema)
    expect(schema).to eq(Ai::Schema.object(kind: Ai::Schema.enum("trip_request", "route_list", "neither")))
    expect(prompt(0)).to include("take it as a trip request", "Pasted text:\nmsg")
    expect(prompt(0)).not_to include("Vehicle Types")
  end

  it "reads a trip request with the Fill from Message reader" do
    data = read("trip_request", trip_request)
    expect(fake_claude.requests.size).to eq(2)
    expect(prompt(1)).to include("Vehicle Types", "Message:\nmsg")
    expect(data[:kind]).to eq("trip_request")
    expect(data.dig(:trip_request, :client_raw)).to eq("Apex Events")
    expect(data.dig(:trip_request, :forms, 0, :trip, :kind)).to eq("ad_hoc")
  end

  it "tries a route list first on a School Run, and a trip request read there stays a School Run" do
    read("trip_request", trip_request, prefer: "route_list")
    expect(prompt(0)).to include("take it as a route list")

    twoway = trip_request.merge(trips: [ trip_request[:trips].first.merge(type: "twoway", return_time: "17:00") ])
    data = read("trip_request", twoway, prefer: "route_list")
    expect(data.dig(:trip_request, :forms, 0)).to include(return_trip: nil)
    expect(data.dig(:trip_request, :forms, 0, :trip, :kind)).to eq("school_run")
  end

  it "reads a route list with the Import Route List reader" do
    data = read("route_list", route_list)
    expect(fake_claude.requests.size).to eq(2)
    expect(data[:kind]).to eq("route_list")
    expect(data[:route_list]).to include(label: "AM 13", session: "am", school: "Red Swastika School")
    expect(data.dig(:route_list, :rows, 0)).to include(name: "Lim Jia Hui", postal: "461443", time: "06:40")
  end

  it "refuses a list without Route List Import, before any rows are read" do
    ActsAsTenant.current_tenant.update!(route_list_import_enabled: false)
    expect { read("route_list") }.to raise_error(ApplicationService::Error, /Route List Import is not turned on for your company/)
    expect(fake_claude.requests.size).to eq(1)
  end

  it "refuses a list in New Booking, before any rows are read" do
    expect { read("route_list", context: "booking") }
      .to raise_error(ApplicationService::Error, "This is a school bus route list. Open Scheduler, New Trip, and add it there")
    expect(fake_claude.requests.size).to eq(1)
  end

  it "says when it is neither" do
    expect { read("neither") }.to raise_error(ApplicationService::Error, "This does not look like a trip request or a route list")
  end

  it "sums the tokens of both calls for the read" do
    fake_claude.reply = [ { kind: "trip_request" }, trip_request ]
    _data, reply = described_class.read(text: "msg")
    expect(reply).to have_attributes(input_tokens: 2400, output_tokens: 160)
  end

  it "shows the kind while it reads" do
    expect(described_class.new.progress("kind" => "route_list", "other" => 1)).to eq(kind: "route_list")
    expect(described_class.new.progress("kind" => "neither")).to eq({})
  end
end
