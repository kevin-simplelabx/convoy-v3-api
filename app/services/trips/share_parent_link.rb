# Parent Tracking Link (V6-D1, Scheduler drawer of a recurring School Run): one public link for every run of the trip ×
# slot (two buses on one School Run = two links). Sharing again gives the same link while it is on; after Turn Off a new
# token. Not for one-off trips, other kinds or School Bus routes (422 not_series).
module Trips
  class ShareParentLink < ApplicationService
    def initialize(occurrence, user)
      @occ = occurrence
      @user = user
    end

    def call
      trip = @occ.trip
      unless trip&.school_run? && trip.recurring? && @occ.school_route_id.nil?
        raise Error.new("A Parent Tracking Link is only for a School Run that repeats. Share the link of this one run instead", code: "not_series")
      end

      link = TrackingLink.series_for(@occ) || create
      ParentLinkLine.call(link)
      link
    end

    private

    def create
      TrackingLink.create!(scope: "series", trip_id: @occ.trip_id, trip_run_id: @occ.trip_run_id, slot_no: @occ.slot_no, created_by: @user)
    rescue ActiveRecord::RecordNotUnique
      TrackingLink.series_for(@occ) or raise
    end
  end
end
