require "rails_helper"

# Ported from the prototype's logic/tests.js ("rate plan", "rate card").
RSpec.describe PeriodPriority do
  period = Struct.new(:name, :days, :time_spans)

  define_method(:per) { |name, days, *spans| period.new(name, days, spans.map { |s| s.split("-").map { Clock.minutes(it) } }) }

  let(:week) { %w[mon tue wed thu fri sat] }
  let(:non) { per("Non", week, "06:00-19:00") }
  let(:peak) { per("Peak", week + %w[sun], "19:00-06:00") }
  let(:sun) { per("Sun", %w[sun], "00:00-23:59") }
  let(:ph) { per("PH", %w[ph], "00:00-23:59") }

  def pay(*list) = described_class.new(list, ph: :only)
  def price(*list) = described_class.new(list, ph: :also)
  def used(priority, date, time, *holidays) = priority.used(Date.iso8601(date), Clock.minutes(time)) { holidays.include?(it.iso8601) }&.name
  def pairs(priority) = priority.overlaps.map { |o| [ o.used.name, o.other.name, o.spans.map { |t| "#{t[:days].join(',')} #{t[:from]}-#{t[:to]}" } ] }

  it "uses the first period in order, and names the one used in an overlap" do
    priority = pay(ph, non, peak, sun)
    expect([ 0, 359, 360, 1200, 1439 ].map { priority.used_on("sun", it).name }).to eq(%w[Peak Peak Sun Peak Peak])
    expect(pairs(priority)).to eq([ [ "Peak", "Sun", [ "sun 0-360", "sun 1140-1440" ] ] ])

    moved = pay(ph, sun, non, peak)
    expect([ 0, 359, 360, 1200, 1439 ].map { moved.used_on("sun", it).name }.uniq).to eq(%w[Sun])
    expect(used(moved, "2026-12-27", "02:00")).to eq("Sun") # the pay sums use the same order
  end

  it "gives a time past midnight to the day it starts" do
    night = per("Night", %w[fri], "21:00-05:00")
    expect(used(pay(night), "2026-12-26", "04:59")).to eq("Night") # Saturday, from Friday night
    expect(used(pay(night), "2026-12-26", "05:00")).to be_nil
    expect(used(pay(night), "2026-12-25", "04:00")).to be_nil
    expect(pay(night).used(Date.new(2026, 12, 25), 1440 + 60).name).to eq("Night")
  end

  it "lists the week by the period used, and the gaps" do
    expect(pay(non).coverage.select { it.first == "mon" }.map { |_, from, to, x| [ from, to, x&.name ] }).to eq([ [ 0, 360, nil ], [ 360, 1140, "Non" ], [ 1140, 1440, nil ] ])
    expect(pay(sun).coverage.select { it.first == "sun" }.map { |_, from, to, x| [ from, to, x&.name ] }).to eq([ [ 0, 1440, "Sun" ] ])
  end

  it "asks again when the days or times of either period change" do
    before = described_class.signature(sun, peak)
    expect(described_class.signature(per("Renamed", %w[sun], "00:00-23:59"), peak)).to eq(before)
    expect(described_class.signature(sun, per("Peak", week + %w[sun], "19:00-05:00"))).not_to eq(before)
    expect(described_class.signature(sun, per("Peak", week, "19:00-06:00"))).not_to eq(before)
  end

  it "finds the periods higher ones cover completely" do
    early = per("Early", %w[mon tue], "06:00-08:00")
    expect(pay(non, early, sun).never_used).to eq([ early ])
    expect(pay(early, non, sun).never_used).to eq([])
  end

  context "with a public holiday (Christmas, a Friday)" do
    let(:day) { per("Day", week + %w[sun], "00:00-23:59") }

    it "counts only PH periods for pay, plus one running on from the night before" do
      expect(used(pay(day, ph), "2026-12-25", "09:00", "2026-12-25")).to eq("PH")
      expect(used(pay(day), "2026-12-25", "09:00", "2026-12-25")).to be_nil
      expect(used(pay(peak, ph), "2026-12-25", "02:00", "2026-12-25")).to eq("Peak")
      eve = per("PH night", %w[ph], "20:00-04:00")
      expect(used(pay(eve), "2026-12-26", "02:00", "2026-12-25")).to eq("PH night")
      expect(pairs(pay(day, ph))).to eq([])
    end

    it "still counts the weekday periods for prices, so a PH period must be above them" do
      expect(used(price(day), "2026-12-25", "09:00", "2026-12-25")).to eq("Day")
      expect(used(price(day, ph), "2026-12-25", "09:00", "2026-12-25")).to eq("Day")
      expect(used(price(ph, day), "2026-12-25", "09:00", "2026-12-25")).to eq("PH")
      expect(used(price(ph, day), "2026-12-24", "09:00", "2026-12-25")).to eq("Day")

      expect(price(day, ph).never_used).to eq([ ph ])
      expect(pairs(price(day, ph))).to eq([ [ "Day", "PH", [ "ph 0-1440" ] ] ])
      expect(price(ph, day).never_used).to eq([])
      expect(pairs(price(ph, day))).to eq([])
    end
  end
end
