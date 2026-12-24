require "rails_helper"
require Rails.root.join("db/migrate/20261225090000_add_codes_to_bookings")

# V8-B1 Booking ID and view-only ID: the alphabet, random and unique across companies (never equal to any other ID of
# either kind), set on create from every source, never changed, the links, what people type, Bookings search, the
# backfill of old bookings (safe to run twice).
RSpec.describe BookingCodes do
  let(:company) { create(:company, code: "SD") }
  let(:other) { create(:company, code: "HC") }
  let(:staff) { create(:user, :admin, company:) }

  def book(company, source: nil, **params)
    within_tenant(company) do
      type = VehicleType.first || create(:vehicle_type, name: "13-seater", seats: 13)
      client = params.delete(:client) || (create(:client, name: "Acme #{SecureRandom.hex(2)}") unless source == "public")
      trip = { kind: "one_way", start_time: "09:00", pax: 5, points: [ { name: "Changi", use: "pu" }, { name: "Marina", use: "do" } ],
               vehicles: [ { vehicle_type_id: type.id, count: 1 } ] }
      Bookings::Save.call(booking: Booking.new, actor: source ? nil : staff, source:,
                          params: { client_id: client&.id, coordinator_name: "Grace", coordinator_phone: "+65 9123 8842",
                                    days: [ { date: (Date.current + 3).iso8601, trips: [ trip ] } ], **params })
    end
  end

  it "gives every booking two random IDs from the alphabet, unique across companies, and keeps them" do
    a = book(company)
    b = book(other, source: "public")
    [ a, b ].each do |booking|
      expect(booking.code).to match(described_class::FORMAT)
      expect(booking.view_code).to match(described_class::FORMAT)
      expect(booking.code).not_to eq(booking.view_code)
      expect(booking.code).not_to match(/[01OI]/)
    end
    expect([ a.code, a.view_code ] & [ b.code, b.view_code ]).to be_empty
    expect(a.booking_url).to eq("https://convoy.sg/booking/#{a.code}")
    expect(a.view_url).to eq("https://convoy.sg/view/#{a.view_code}")

    within_tenant(company) do
      expect { a.update!(code: "ABCDEFGH") }.to raise_error(ActiveRecord::ActiveRecordError)
      expect(a.reload.code).not_to eq("ABCDEFGH")
    end
  end

  it "never gives an ID that is already a Booking ID or a view-only ID" do
    taken = book(company)
    allow(SecureRandom).to receive(:random_number).and_return(*taken.view_code.chars.map { described_class::ALPHABET.index(it) },
                                                              *taken.code.chars.map { described_class::ALPHABET.index(it) },
                                                              *Array.new(8, 0))
    expect(described_class.generate).to eq("22222222")
  end

  it "reads what people type: a pasted link, small letters, spaces and dashes" do
    expect(described_class.normalize("https://convoy.sg/booking/k7mp-3xqt")).to eq("K7MP3XQT")
    expect(described_class.normalize("convoy.sg/view/v9hd-4rwn")).to eq("V9HD4RWN")
    expect(described_class.normalize(" k7mp 3xqt ")).to eq("K7MP3XQT")
    expect(described_class.valid?("K7MP3XQ0")).to be(false)
    expect(described_class.valid?("K7MP3XQ")).to be(false)
  end

  it "takes the link host from BOOKING_WEB_URL" do
    stub_const("ENV", ENV.to_h.merge("BOOKING_WEB_URL" => "https://staging.convoy.sg/"))
    expect(described_class.booking_url("K7MP3XQT")).to eq("https://staging.convoy.sg/booking/K7MP3XQT")
  end

  it "finds a booking in the Bookings search by either ID" do
    booking = book(company)
    book(company)
    within_tenant(company) do
      expect(Booking.search(booking.code.downcase).pluck(:id)).to eq([ booking.id ])
      expect(Booking.search("https://convoy.sg/view/#{booking.view_code}").pluck(:id)).to eq([ booking.id ])
    end
  end

  it "backfills old bookings once and leaves those with IDs alone (safe to run twice)" do
    booking = book(company)
    migration = AddCodesToBookings.new
    migration.verbose = false
    expect { migration.send(:backfill) }.not_to(change { Booking.unscoped.where(id: booking.id).pick(:code, :view_code) })
    taken = Set.new(Booking.unscoped.pluck(:code, :view_code).flatten)
    fresh = migration.send(:fresh, taken)
    expect(fresh).to match(described_class::FORMAT)
    expect(taken).not_to include(fresh)
  end
end
