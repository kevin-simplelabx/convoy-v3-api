require "rails_helper"

RSpec.describe Geo do
  describe ".inside?" do
    let(:square) { [ [ 0, 0 ], [ 0, 10 ], [ 10, 10 ], [ 10, 0 ] ] }

    it "is true inside the ring and false outside it" do
      expect(described_class.inside?([ 5, 5 ], square)).to be true
      expect(described_class.inside?([ 15, 15 ], square)).to be false
    end
  end

  describe ".inside_rings?" do
    let(:outer) { [ [ 0, 0 ], [ 0, 10 ], [ 10, 10 ], [ 10, 0 ] ] }
    let(:hole) { [ [ 3, 3 ], [ 3, 7 ], [ 7, 7 ], [ 7, 3 ] ] }

    it "is true for a plain single ring (no hole)" do
      expect(described_class.inside_rings?([ 5, 5 ], [ outer ])).to be true
      expect(described_class.inside_rings?([ 15, 15 ], [ outer ])).to be false
    end

    it "is false inside a hole, even though the point is inside the outer ring too (the rings.any? bug)" do
      # rings.any? would wrongly say true here: the point is inside the outer ring, and any? never looks further.
      expect([ outer, hole ].any? { described_class.inside?([ 5, 5 ], it) }).to be true
      expect(described_class.inside_rings?([ 5, 5 ], [ outer, hole ])).to be false
    end

    it "is true for a point inside the outer ring but outside the hole" do
      expect(described_class.inside_rings?([ 1, 1 ], [ outer, hole ])).to be true
    end

    it "is true for a point inside either part of a shape split into several disjoint parts" do
      island = [ [ 20, 20 ], [ 20, 25 ], [ 25, 25 ], [ 25, 20 ] ]
      expect(described_class.inside_rings?([ 5, 5 ], [ outer, island ])).to be true
      expect(described_class.inside_rings?([ 22, 22 ], [ outer, island ])).to be true
      expect(described_class.inside_rings?([ 50, 50 ], [ outer, island ])).to be false
    end

    it "is false outside every ring" do
      expect(described_class.inside_rings?([ -1, -1 ], [ outer, hole ])).to be false
    end
  end
end
