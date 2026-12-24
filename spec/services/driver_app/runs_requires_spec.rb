require "rails_helper"

# What the Driver app asks for on a run: names (School Bus, School Run with a list), a count (School Run without a list,
# Corporate Shuttle with head count), nothing for ad hoc / charter, airport and disposal.
RSpec.describe DriverApp::Runs, ".requires" do
  let(:company) { create(:company) }
  let(:date) { Date.new(2026, 11, 3) }

  def requires(trip) = within_tenant(company) { described_class.requires(Struct.new(:trip, :date, :school_route).new(trip, date, nil)) }

  it "counts a School Run without a name list and asks for names once it has one" do
    trip = within_tenant(company) { create(:trip, kind: :school_run, direction: "to_school") }
    expect(requires(trip)).to eq("count")
    within_tenant(company) { trip.stops.first.students.create!(name: "Tan Wei") }
    expect(requires(trip)).to eq("attendance")
  end

  it "counts a Corporate Shuttle only when it asks for it, and never an ad hoc or disposal trip" do
    within_tenant(company) do
      shuttle = create(:trip) # a shuttle needs a timetable: the kind is switched on the row
      shuttle.update_columns(kind: "corporate_shuttle", head_count: true) # rubocop:disable Rails/SkipsModelValidations
      expect(requires(shuttle)).to eq("count")
      %w[ad_hoc disposal].each do |kind|
        trip = create(:trip)
        trip.update_columns(kind:, head_count: true) # rubocop:disable Rails/SkipsModelValidations
        expect(requires(trip)).to be_nil
      end
    end
  end

  it "ignores head_count on any trip but a Corporate Shuttle when saved" do
    trip = within_tenant(company) { create(:trip, kind: :ad_hoc, head_count: true) }
    expect(trip.head_count).to be(false)
  end
end
