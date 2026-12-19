# Live Ops (V5-D1): views that each watch one corporate or school client today. A client's runs today are
# - our own trips for the client,
# - sub-contracted trips whose Service For is the client (by name: Service For is typed text, not a link),
# - the School Bus routes of the client's school (`schools.client_id`) or of a school linked to one of its sites
#   (`client_sites.school_id`, "This Site Is a School").
# Left out: removed runs, Dry Runs, the second part of a handover (one row per run, as the prototype).
module LiveViews
  # Not started yet but starting within this = On the Way
  ON_THE_WAY = 30.minutes
  # The Next 2 Hours KPI
  NEXT = 2.hours
  # "Starts in N min" for a run with no vehicle
  STARTS_SOON = 60.minutes
  KIND_NAMES = Trip::KIND_NAMES.merge("school_route" => "School Route").freeze

  INCLUDES = [ :client, :driver, :operator_driver,
               { vehicle: %i[live_position operator], trip: :stops, trip_run: :times, school_route: [ :stops, { plan: :school } ] } ].freeze

  module_function

  # Schools whose routes a client watches: its own school and schools linked to its sites.
  def school_ids(client)
    (School.where(client_id: client.id).pluck(:id) + client.sites.where.not(school_id: nil).pluck(:school_id)).uniq
  end

  # The client's runs on a date (not loaded).
  def occurrences(client, date)
    trips = Trip.where(client_id: client.id)
                .or(Trip.where(subcontracted: true).where("lower(btrim(trips.service_for)) = ?", client.name.to_s.strip.downcase))
    routes = SchoolRoute.joins(:plan).where(school_plans: { school_id: school_ids(client) })
    base = TripOccurrence.where(date:, part: 1).where.not(status: "removed").where.not(kind: "dry_run")
    base.where(trip_id: trips.select(:id)).or(base.where(school_route_id: routes.select(:id)))
  end

  # The client's runs today as Live Ops runs, by start time.
  def runs(client, now: Time.current)
    sites = client.sites.to_a
    site_of_school = sites.select(&:school_id).index_by(&:school_id)
    occurrences(client, now.to_date).includes(*INCLUDES).order(:starts_at, :id).map do |occ|
      Run.new(occ, now:, sites:, site_of_school:)
    end
  end
end
