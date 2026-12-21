# Daily (Occurrences::Daily, inside a company): removes tracking links 7 days after they close. Run links: after expires_at.
# Series (Parent Tracking Links): after Turn Off, or after their valid_until (trip's last date, else a year after sharing),
# or after the trip was deleted. A removed link answers 404 instead of 410.
module TrackingLinks
  class Purge < ApplicationService
    def call
      cut = Time.current - TrackingLink::KEPT_AFTER_CLOSE
      TrackingLink.scope_run.where(expires_at: ...cut).delete_all
      TrackingLink.scope_series.where(turned_off_at: ...cut).delete_all
      ids = TrackingLink.series_on.includes(:company, :trip).find_each.filter_map do |l|
        l.id if (l.trip.discarded_at && l.trip.discarded_at < cut) || l.valid_until < cut.to_date
      end
      TrackingLink.where(id: ids).delete_all
    end
  end
end
