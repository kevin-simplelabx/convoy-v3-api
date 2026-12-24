require "rails_helper"

# V8-B7: model errors → fields [{ field, code, message }] as the FE sent them.
RSpec.describe ErrorFields do
  let(:company) { create(:company) }

  it "maps Rails types to our codes and writes a whole sentence with the real value" do
    within_tenant(company) do
      create(:vehicle, plate: "PD997M")
      bus = Vehicle.new(plate: "PD997M")
      bus.valid?
      expect(described_class.from(bus)).to include(field: "plate", code: "exists",
                                                   message: "PD997M is already used for another vehicle. Enter a different plate")
    end
  end

  it "names a belongs_to by its key, keeps a model's own sentence and a named code, and leaves base out" do
    within_tenant(company) do
      trip = Trip.new(kind: "ad_hoc")
      trip.valid?
      trip.errors.add(:start_time, :stop_time_order, message: "Stop 2 is at 07:50, not after stop 1 at 08:00. Change one of the times")
      trip.errors.add(:end_time, "is before the start")
      trip.errors.add(:base, "Enter the drop-off point")
      fields = described_class.from(trip)
      expect(fields).to include({ field: "client_id", code: "required", message: "Pick the client this trip is for, at the top of the form" },
                                { field: "start_time", code: "stop_time_order", message: "Stop 2 is at 07:50, not after stop 1 at 08:00. Change one of the times" },
                                { field: "end_time", code: "invalid", message: "End time is before the start" })
      expect(fields.pluck(:field)).not_to include("base", "")
      expect(described_class.message(trip)).to eq(fields.first[:message])
    end
  end

  it "gives the first base message when no field is to blame" do
    record = within_tenant(company) { Trip.new }
    record.errors.add(:base, "Enter the drop-off point")
    expect(described_class.from(record)).to eq([])
    expect(described_class.message(record)).to eq("Enter the drop-off point")
  end

  it "adds a prefix for a record that sits under another param" do
    record = within_tenant(company) { Trip.new }
    record.errors.add(:start_time, :blank)
    expect(described_class.from(record, prefix: "return_trip")).to eq([ { field: "return_trip.start_time", code: "required", message: "Enter the start time" } ])
  end
end

RSpec.describe ApplicationService::Error do
  it "turns field: into one fields row with the error's code and message" do
    e = described_class.new("Give a reason", code: "reason_required", field: :reason)
    expect(e.fields).to eq([ { field: "reason", code: "reason_required", message: "Give a reason" } ])
    expect(described_class.new("No field").fields).to eq([])
  end

  it "keeps several fields as given" do
    e = described_class.new("Fix the times", fields: [ { field: "start_time", code: "invalid", message: "Pick a start time" },
                                                       { "field" => "end_time", "code" => "invalid", "message" => "Pick an end time" } ])
    expect(e.fields.pluck(:field)).to eq(%w[start_time end_time])
  end
end
