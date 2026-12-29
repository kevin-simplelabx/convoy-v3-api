# Convoy App › Shuttles, the staff rider side of a Managed Client's corporate shuttle. A person reaches an employer only
# through an accepted, not paused client_riders link (the work email matched the client's domain and is verified within
# 12 months). Everything about the employer's routes is read inside that link's company and its time zone (`within`), so
# "today" is the company's today. Routes are the client's corporate_shuttle trips; runs are the resolved trip_occurrences
# (no virtual runs: beyond the 120-day horizon there is nothing to show).
module ConvoyApp
  module Shuttles
    DIRECTIONS = { 1 => "Morning", 2 => "Evening" }.freeze
    STRIP_DAYS = 14
    # How far a "Next change" banner looks ahead, and how far a "Service resumes" date is searched.
    NEXT_CHANGE_DAYS = 7
    RESUME_DAYS = 14
    # The schedule month picker ends this many days from today.
    SCHEDULE_DAYS = 92
    # V3 H1: a stop this close to the phone puts a route in Your Shuttles; a region "has" the phone when one of its stops is
    # this close; a loop = Direction 1 ends this close to where it starts (or at the same site / name).
    NEAR_M = 1_500
    REGION_M = 60_000
    LOOP_M = 150

    # A region = one transport company's account (its country) where the employer has shuttles; `domain` = the work email
    # domain the link matched, which ties the employer's links in several companies together.
    Employer = Data.define(:link, :company, :client) do
      def id = link.id
      def domain = link.matched_email.to_s.split("@").last.to_s.downcase

      def region = { id:, code: company.country, name: Country.lookup(company.country)&.name || company.country, by: company.name }

      def json
        name = client.name
        caps = name.scan(/[A-Z]/)
        { id:, name:, mark: (caps.size >= 2 ? caps.join : name.split.map { it[0] }.join).first(2).upcase, by: company.name, company_id: company.id,
          region: region.slice(:code, :name) }
      end
    end

    module_function

    # The employers a person can use: accepted links whose work email is not overdue, of active companies and kept clients.
    def employers(account, today: Date.current)
      links = ActsAsTenant.without_tenant { ClientRider.live.where(app_account_id: account.id).to_a }
      links = links.select { email_live?(account, it, today) }
      companies = Company.active.where(id: links.map(&:company_id).uniq).index_by(&:id)
      links.filter_map do |link|
        company = companies[link.company_id] or next
        client = ActsAsTenant.with_tenant(company) { Client.kept.find_by(id: link.client_id) } or next
        Employer.new(link:, company:, client:)
      end.sort_by { [ it.client.name.downcase, it.id ] }
    end

    # The link's matched work email is still on the account and verified within 12 months (else the link is paused).
    def email_live?(account, link, today = Date.current)
      identity = account.identities.find { it.email? && it.work? && it.value == link.matched_email }
      identity.present? && !identity.links_paused?(today)
    end

    def employer!(account, id) = employers(account).find { it.id == id.to_i } || raise(ActiveRecord::RecordNotFound)

    # Run inside the employer's company (tenant) and time zone.
    def within(employer, &) = Parents.within(employer.company, &)

    # The employer's routes that still run: corporate shuttle trips of the client (ended ones are left out). Inside `within`.
    def trips(employer, today) = trips_of([ employer.client.id ], today)

    def trips_of(client_ids, today)
      Trip.kept.where(client_id: client_ids, kind: "corporate_shuttle").where("ends_on IS NULL OR ends_on >= ?", today)
          .includes(:client_site, Trip.shape(:vehicle_slots, { stops: :client_site, runs: %i[times slots] }), assignments: :slots).order(:title, :id)
    end

    # The route (trip) of an employer by id, else 404. Inside `within`.
    def trip!(employer, id, today) = trips(employer, today).find(id)

    # Site names and route tags: the chips of a route.
    def tags(trip)
      (([ trip.client_site ] + trip.stops.map(&:client_site)).compact.map(&:name) + trip.route_tags).uniq
    end

    # The directions a route runs (a direction needs runs and stops): [1] or [1, 2].
    def directions(trip)
      [ 1, 2 ].select { |d| trip.runs.any? { it.direction == d } && trip.stops_in(d).size >= 2 }
    end

    def hm(minutes) = Clock.hm(minutes)

    # { direction: 1, name: "Morning", dest: "To East Coast Office" } of the directions a route has.
    def direction_list(trip) = directions(trip).map { { direction: it, name: DIRECTIONS.fetch(it), dest: dest(trip, it) } }

    # V3 G1 / H1: what the bus sign says (Route Label, else the trip name).
    def route_label(trip) = trip.route_label.presence || trip.title

    # Direction 1 ends where it starts (same site, same name or within LOOP_M).
    def loop?(trip)
      stops = trip.stops_in(1)
      return false if stops.size < 2

      a, b = stops.first, stops.last
      (a.client_site_id && a.client_site_id == b.client_site_id) || a.name.casecmp?(b.name) ||
        (a.lat && b.lat && Geo.metres([ a.lat, a.lng ], [ b.lat, b.lng ]) <= LOOP_M)
    end

    # "loop", "both" (Return Direction on, both directions run) or "one_way".
    def shape(trip)
      return "loop" if loop?(trip)

      directions(trip).size == 2 ? "both" : "one_way"
    end

    # A stop as riders name a place: its client site, else the stop name.
    def place(stop, direction = 1) = stop.client_site&.name || stop.name_in(direction)

    # A direction named by where it goes: "To East Coast Office", or "Loop".
    def dest(trip, direction)
      return "Loop" if loop?(trip)

      last = trip.stops_in(direction).last
      last ? "To #{place(last, direction)}" : DIRECTIONS.fetch(direction)
    end

    # The sites a route serves (Going to): the trip's site and every stop's site.
    def sites(trip) = ([ trip.client_site ] + trip.stops.map(&:client_site)).compact.map(&:name).uniq

    # The one site a route is listed under: the site at the end of Direction 1, else at its start, else the trip's, else the last stop.
    def route_site(trip)
      stops = trip.stops_in(1)
      stops.last&.client_site&.name || stops.first&.client_site&.name || trip.client_site&.name || stops.last&.name
    end

    # The home end of a route (what "near you" measures): Direction 1 stops that are not at a client site (the work end), or
    # all but the last stop when no stop has a site. Loops have none.
    def home_stops(trip)
      return [] if loop?(trip)

      stops = trip.stops_in(1)
      stops.any?(&:client_site_id) ? stops.reject(&:client_site_id) : stops[0...-1]
    end
  end
end
