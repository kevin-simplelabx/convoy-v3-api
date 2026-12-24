require "rails_helper"

# V8-E1 Fill with Convoy AI: one read, a trip request or a route list.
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

  def read(reply, **options)
    fake_claude.reply = reply
    described_class.read(text: "msg", options:).first
  end

  def prompt = fake_claude.requests.last[:messages].first[:content].last[:text]

  it "asks once with one schema holding both answers (the old schemas reused)" do
    read({ kind: "trip_request", trip_request:, route_list: nil })
    schema = fake_claude.requests.last.dig(:output_config, :format, :schema)
    expect(schema[:required]).to eq(%w[kind trip_request route_list])
    expect(schema.dig(:properties, :trip_request, :anyOf).first).to eq(Ai::Readers::TripMessage.schema)
    expect(schema.dig(:properties, :route_list, :anyOf).first).to eq(Ai::Readers::RouteList.schema)
    expect(prompt).to include("take it as a trip request", "Vehicle Types", "school bus route list", "Pasted text:\nmsg")
  end

  it "fills a trip request as Fill from Message did" do
    data = read({ kind: "trip_request", trip_request:, route_list: nil })
    expect(data[:kind]).to eq("trip_request")
    expect(data.dig(:trip_request, :client_raw)).to eq("Apex Events")
    expect(data.dig(:trip_request, :forms, 0, :trip, :kind)).to eq("ad_hoc")
  end

  it "tries a route list first on a School Run, and a trip request read there stays a School Run" do
    read({ kind: "trip_request", trip_request:, route_list: nil }, prefer: "route_list")
    expect(prompt).to include("take it as a route list")

    twoway = trip_request.merge(trips: [ trip_request[:trips].first.merge(type: "twoway", return_time: "17:00") ])
    data = read({ kind: "trip_request", trip_request: twoway, route_list: nil }, prefer: "route_list")
    expect(data.dig(:trip_request, :forms, 0)).to include(return_trip: nil)
    expect(data.dig(:trip_request, :forms, 0, :trip, :kind)).to eq("school_run")
  end

  it "reads a route list with the Import Route List cleaning" do
    data = read({ kind: "route_list", trip_request: nil, route_list: })
    expect(data[:kind]).to eq("route_list")
    expect(data[:route_list]).to include(label: "AM 13", session: "am", school: "Red Swastika School")
    expect(data.dig(:route_list, :rows, 0)).to include(name: "Lim Jia Hui", postal: "461443", time: "06:40")
  end

  it "does not read a list without Route List Import, nor in New Booking" do
    ActsAsTenant.current_tenant.update!(route_list_import_enabled: false)
    expect { read({ kind: "route_list", trip_request: nil, route_list: nil }) }
      .to raise_error(ApplicationService::Error, /Route List Import is not turned on for your company/)
    expect(prompt).to include("set kind to route_list and route_list to null")

    ActsAsTenant.current_tenant.update!(route_list_import_enabled: true)
    expect { read({ kind: "route_list", trip_request: nil, route_list: }, context: "booking") }
      .to raise_error(ApplicationService::Error, "This is a school bus route list. Open Scheduler, New Trip, and add it there")
    expect(prompt).to include("route_list to null")
  end

  it "says when it is neither" do
    expect { read({ kind: "neither", trip_request: nil, route_list: nil }) }
      .to raise_error(ApplicationService::Error, "This does not look like a trip request or a route list")
  end

  it "shows progress from the part of the answer that is in" do
    reader = described_class.new(prefer: "trip_request")
    partial = Ai::PartialJson.parse({ kind: "trip_request", trip_request: trip_request }.to_json[0..-60])
    expect(reader.progress(partial)).to eq(kind: "trip_request", trips: 1, route: { from: "Marina Bay Sands", to: "Changi Airport T3" },
                                           client: "Apex Events")
    list = Ai::PartialJson.parse({ kind: "route_list", route_list: }.to_json)
    expect(reader.progress(list)).to eq(kind: "route_list", label: "AM 13", session: "am", school: "Red Swastika School", students: 1)
    expect(Ai::Readers::LogCard.new.progress("is_log_card" => true, "plate" => "PD3318K", "make" => "")).to eq(plate: "PD3318K")
  end
end
