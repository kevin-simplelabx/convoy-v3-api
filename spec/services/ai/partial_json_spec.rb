require "rails_helper"

RSpec.describe Ai::PartialJson do
  it "keeps only the values that are complete" do
    expect(described_class.parse('{"kind":"route_list","route_list":{"label":"AM 13","rows":[{"name":"Lim"},{"name":"Go')).to eq(
      "kind" => "route_list", "route_list" => { "label" => "AM 13", "rows" => [ { "name" => "Lim" } ] }
    )
    expect(described_class.parse('{"client":"Apex Ev')).to eq({})
    expect(described_class.parse('{"a":"x, {y}","b":')).to eq("a" => "x, {y}")
    expect(described_class.parse('{"a":"say \\"hi\\"","b":[1,2')).to eq("a" => "say \"hi\"", "b" => [ 1 ])
  end

  it "parses a whole answer and gives nil before anything is complete" do
    expect(described_class.parse('{"a":1}')).to eq("a" => 1)
    expect(described_class.parse("")).to be_nil
    expect(described_class.parse('"abc')).to be_nil
  end
end
