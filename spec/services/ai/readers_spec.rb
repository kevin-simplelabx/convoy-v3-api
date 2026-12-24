require "rails_helper"

RSpec.describe "Ai readers" do
  it "cleans a log card reply" do
    fake_claude.reply = { is_log_card: true, plate: "pd 3318 k", make: "Toyota", model: "HiAce", year_made: "2023",
                          registered_on: "2023-02-14", chassis_number: "trh223-1", engine_number: "", coe_expires_on: "14/02/2033",
                          road_tax_expires_on: "2026-12-31", seats: "13 seats" }
    data, = Ai::Readers::LogCard.read(text: "card")
    expect(data).to eq(plate: "PD3318K", make: "Toyota", model: "HiAce", year_made: 2023, registered_on: "2023-02-14",
                       chassis_number: "TRH223-1", road_tax_expires_on: "2026-12-31", seats: 13)
  end

  it "rejects a document that is not a log card" do
    fake_claude.reply = { is_log_card: false }
    expect { Ai::Readers::LogCard.read(text: "x") }.to raise_error(ApplicationService::Error, /log card/)
  end

  it "cleans an insurance reply" do
    fake_claude.reply = { is_insurance: true, kind: "invoice", plate: "PC7475L", insurer: "Income Insurance Limited",
                          premium: "S$ 2,450.00", gst: "220.50", total: "2670.5", ends_on: "2027-03-31", starts_on: "" }
    data, = Ai::Readers::Insurance.read(text: "x")
    expect(data).to include(kind: "invoice", premium: "2450.0", gst: "220.5", total: "2670.5", ends_on: "2027-03-31")
    expect(data).not_to have_key(:starts_on)
  end

  it "cleans a rental agreement reply" do
    fake_claude.reply = { is_agreement: true, plate: "pd 6604 e", rental_company: " Lion City  Coach Rentals ", monthly_price: "S$ 3,200.00",
                          starts_on: "2026-09-10", ends_on: "" }
    data, = Ai::Readers::RentalAgreement.read(text: "x")
    expect(data).to eq(plate: "PD6604E", rental_company: "Lion City Coach Rentals", monthly_price: "3200.0", starts_on: "2026-09-10")
  end

  it "rejects a document that is not a rental agreement" do
    fake_claude.reply = { is_agreement: false }
    expect { Ai::Readers::RentalAgreement.read(text: "x") }.to raise_error(ApplicationService::Error, /rental agreement/)
  end

  it "cleans a school calendar reply" do
    fake_claude.reply = { is_calendar: true, label: "Term",
                          terms: [ { starts_on: "2027-03-15", ends_on: "2027-05-28" }, { starts_on: "2027-01-04", ends_on: "2027-03-12" },
                                   { starts_on: "bad", ends_on: "2027-12-01" } ],
                          holidays: [ { name: " Good  Friday ", starts_on: "2027-03-26", ends_on: "" },
                                      { name: "Teachers' Day", starts_on: "2027-01-20", ends_on: "2027-01-19" },
                                      { name: "", starts_on: "2027-02-01", ends_on: "" } ] }
    data, = Ai::Readers::SchoolCalendar.read(text: "x")
    expect(data).to eq(label: "Term", year: 2027,
                       terms: [ { starts_on: "2027-01-04", ends_on: "2027-03-12" }, { starts_on: "2027-03-15", ends_on: "2027-05-28" } ],
                       holidays: [ { name: "Teachers' Day", starts_on: "2027-01-20", ends_on: "2027-01-20" },
                                   { name: "Good Friday", starts_on: "2027-03-26", ends_on: "2027-03-26" } ])
  end

  it "calls two school calendar periods semesters" do
    fake_claude.reply = { is_calendar: true, label: "", terms: [ { starts_on: "2027-01-04", ends_on: "2027-06-04" },
                                                                { starts_on: "2027-07-05", ends_on: "2027-11-26" } ], holidays: [] }
    data, = Ai::Readers::SchoolCalendar.read(text: "x")
    expect(data).to include(label: "Semester", holidays: [])
  end

  it "rejects a document that is not a school calendar or has no terms" do
    fake_claude.reply = { is_calendar: false }
    expect { Ai::Readers::SchoolCalendar.read(text: "x") }.to raise_error(ApplicationService::Error, /school calendar/)
    fake_claude.reply = { is_calendar: true, terms: [], holidays: [] }
    expect { Ai::Readers::SchoolCalendar.read(text: "x") }.to raise_error(ApplicationService::Error, /No terms/)
  end
end
