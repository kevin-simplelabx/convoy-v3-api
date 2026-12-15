# One drive between two pins as OSRM answered it (km, seconds), shared by every company and kept 30 days. Read and written
# by Roads only.
# == Schema Information
#
# Table name: road_legs
# Database name: primary
#
#  id         :bigint           not null, primary key
#  fetched_at :timestamptz      not null
#  from_lat   :decimal(8, 5)    not null
#  from_lng   :decimal(8, 5)    not null
#  km         :decimal(9, 3)    not null
#  seconds    :integer          not null
#  to_lat     :decimal(8, 5)    not null
#  to_lng     :decimal(8, 5)    not null
#
# Indexes
#
#  index_road_legs_on_fetched_at  (fetched_at)
#  index_road_legs_on_pair        (from_lat,from_lng,to_lat,to_lng) UNIQUE
#
class RoadLeg < ApplicationRecord
  TTL = 30.days
  LOOKUP_SLICE = 1000

  scope :fresh, -> { where(fetched_at: TTL.ago..) }

  # { [from, to] => RoadLeg } for pairs of already rounded [lat, lng] points; only answers younger than 30 days.
  def self.lookup(pairs)
    pairs.uniq.each_slice(LOOKUP_SLICE).each_with_object({}) do |slice, found|
      tuples = slice.map { |a, b| "(#{[ *a, *b ].map { Float(it) }.join(', ')})" }.join(", ")
      fresh.where("(from_lat, from_lng, to_lat, to_lng) IN (#{tuples})").find_each do |leg|
        found[[ [ leg.from_lat.to_f, leg.from_lng.to_f ], [ leg.to_lat.to_f, leg.to_lng.to_f ] ]] = leg
      end
    end
  end

  # rows: [{ from: [lat, lng], to: [lat, lng], km:, seconds: }]
  def self.store(rows)
    return if rows.empty?

    now = Time.current
    upsert_all(rows.uniq { [ it[:from], it[:to] ] }.map do |r|
      { from_lat: r[:from][0], from_lng: r[:from][1], to_lat: r[:to][0], to_lng: r[:to][1], km: r[:km], seconds: r[:seconds], fetched_at: now }
    end, unique_by: :index_road_legs_on_pair)
  end

  def self.purge = where(fetched_at: ...TTL.ago).delete_all
end
