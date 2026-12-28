require "rails_helper"

# V9-A1: the table of the change note (2026-12-26-all-time-format) and the cases of the prototype's logic/tests.js.
RSpec.describe TimeText do
  def plain(text) = text&.tr(" ", " ")&.delete("⁠")

  {
    "08:30" => [ "8:30 AM", "08:30", "上午8:30" ],
    "12:00" => [ "12:00 PM", "12:00", "下午12:00" ],
    "00:00" => [ "12:00 AM", "00:00", "上午12:00" ],
    "00:05" => [ "12:05 AM", "00:05", "上午12:05" ],
    "17:35" => [ "5:35 PM", "17:35", "下午5:35" ],
    "23:59" => [ "11:59 PM", "23:59", "下午11:59" ],
    1500 => [ "1:00 AM +1", "01:00 +1", "上午1:00 +1" ]
  }.each do |value, (twelve, twenty_four, chinese)|
    it "shows #{value} as #{twelve}, #{twenty_four}, #{chinese}" do
      expect([ plain(described_class.hm(value, "12")), described_class.hm(value, "24"), plain(described_class.hm(value, "12", locale: "zh-TW")) ])
        .to eq([ twelve, twenty_four, chinese ])
      expect(described_class.hm(value, "24", locale: "zh")).to eq(twenty_four)
    end
  end

  {
    %w[08:00 08:45] => [ "8:00–8:45 AM", "08:00–08:45", "上午8:00–8:45" ],
    %w[11:30 12:15] => [ "11:30 AM–12:15 PM", "11:30–12:15", "上午11:30–下午12:15" ],
    %w[12:00 12:15] => [ "12:00–12:15 PM", "12:00–12:15", "下午12:00–12:15" ],
    [ 1380, 1500 ] => [ "11:00 PM–1:00 AM +1", "23:00–01:00 +1", "下午11:00–上午1:00 +1" ],
    [ 1500, 1530 ] => [ "1:00–1:30 AM +1", "01:00–01:30 +1", "上午1:00–1:30 +1" ],
    [ 480, nil ] => [ "8:00 AM", "08:00", "上午8:00" ]
  }.each do |(from, to), (twelve, twenty_four, chinese)|
    it "shows #{from} to #{to.inspect} as #{twelve}" do
      expect([ plain(described_class.range(from, to, "12")), described_class.range(from, to, "24"), plain(described_class.range(from, to, "12", locale: "zh")) ])
        .to eq([ twelve, twenty_four, chinese ])
    end
  end

  it "shows a moment in the current time zone, with seconds when asked, and never breaks before AM / PM" do
    at = Time.zone.local(2026, 12, 28, 17, 35, 12)
    expect(described_class.at(at, "12")).to eq("5:35 PM")
    expect(described_class.at(at, "12", seconds: true)).to eq("5:35:12 PM")
    expect(described_class.at(at, "24", seconds: true)).to eq("17:35:12")
    expect(described_class.at(at.utc, "24")).to eq("17:35")
    expect([ described_class.hm(nil, "12"), described_class.at(nil, "12") ]).to eq([ nil, nil ])
  end

  it "uses the reader's own format, else the company's, else 12-hour; a text that is saved always the company's" do
    company = create(:company, time_format: "24")
    expect(plain(described_class.hm(450))).to eq("7:30 AM")
    ActsAsTenant.with_tenant(company) do
      expect(described_class.hm(450)).to eq("07:30")
      Current.set(time_format: "12") do
        expect(plain(described_class.hm(450))).to eq("7:30 AM")
        expect(Company.time_text(450)).to eq("07:30")
      end
    end
  end
end
