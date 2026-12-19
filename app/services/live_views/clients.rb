# The clients a Live Ops view can watch (the New / Edit View dialog): kept corporate and school clients, by name, each with
# `school` (it has a school, or a site linked to one), `sites` and `trips_today` (runs today, as the board counts them before
# filters, cancelled ones included). Counted in a few grouped queries, not per client.
module LiveViews
  class Clients < ApplicationService
    def initialize(now: Time.current)
      @date = now.to_date
    end

    def call
      clients = Client.kept.company.order(:name).includes(:sites).to_a
      schools = School.where(client_id: clients.map(&:id)).pluck(:id, :client_id)
      by_route = route_counts
      own = base.where.not(trip_id: nil).joins(:trip).group("trips.client_id").count
      sub = base.joins(:trip).where(trips: { subcontracted: true }).group("lower(btrim(trips.service_for))").count
      clients.map do |c|
        school_ids = (schools.filter_map { |id, cid| id if cid == c.id } + c.sites.filter_map(&:school_id)).uniq
        { id: c.id, name: c.name, school: school_ids.any?, sites: c.sites.size,
          trips_today: own[c.id].to_i + sub[c.name.to_s.strip.downcase].to_i + school_ids.sum { by_route[it].to_i } }
      end
    end

    private

    def base = TripOccurrence.where(date: @date, part: 1).where.not(status: "removed").where.not(kind: "dry_run")

    def route_counts
      base.where.not(school_route_id: nil).joins(school_route: :plan).group("school_plans.school_id").count
    end
  end
end
