# Convoy App › Shuttles list (V3 H1, rebuilt; HTML `shl`): Your Shuttles (usual, pinned, a home-end stop within 1.5 km of
# the phone; at most 5, the usual first), Find a Route (search, Going to sites, all routes grouped by site) and the regions.
#
# Employers and regions: a person's live staff links are grouped by the work email domain they matched (one employer, e.g.
# google.com). Each link of a group is a **region** = one transport company's account and its country. Only links the person
# accepted count (an invited link stays on Organisations), so nothing of a company is read without the person's tap.
# Home region = the one holding the person's usual shuttle (the latest saved), else the first link. The phone (lat / lng)
# puts the page in the region with a stop within 60 km; it only counts for "near you" inside the region on show.
#   RouteList.call(account:, employer_id: nil, region_id: nil, lat: nil, lng: nil, q: nil, site: nil, now: Time.current)
#   employer_id = any link of the employer (default the first employer); region_id = a link of that employer picked by hand.
module ConvoyApp
  module Shuttles
    class RouteList < ApplicationService
      MINE = 5
      WHY_ORDER = %w[usual pinned near].freeze

      Region = Data.define(:employer, :trips)

      def initialize(account:, employer_id: nil, region_id: nil, lat: nil, lng: nil, q: nil, site: nil, now: Time.current)
        @account = account
        @employer_id = employer_id.presence
        @region_id = region_id.presence
        @phone = location(lat, lng)
        @q = q.to_s.strip.downcase.presence
        @site = site.presence
        @now = now
      end

      def call
        groups = Shuttles.employers(@account).group_by(&:domain).values
        return empty if groups.empty?

        group = @employer_id ? groups.find { |g| g.any? { it.id == @employer_id.to_i } } || raise(ActiveRecord::RecordNotFound) : groups.first
        regions = group.map { |e| Shuttles.within(e) { Region.new(employer: e, trips: Shuttles.trips(e, Time.zone.today).to_a.select { Shuttles.directions(it).any? }) } }
        home = home_region(regions)
        picked = @region_id && (regions.find { it.employer.id == @region_id.to_i } || raise(ActiveRecord::RecordNotFound))
        located = @phone && regions.filter_map { |r| d = nearest(r) and [ r, d ] }.min_by(&:last)&.first
        shown = picked || located || home
        here = located == shown ? @phone : nil

        Shuttles.within(shown.employer) do
          page(groups, group, regions, home, shown, here, from_location: !picked && located == shown && shown != home)
        end
      end

      private

      def location(lat, lng)
        return if lat.blank? || lng.blank?

        point = [ Float(lat), Float(lng) ]
        point if point[0].between?(-90, 90) && point[1].between?(-180, 180)
      rescue ArgumentError, TypeError
        nil
      end

      def empty
        { employers: [], employer: nil, region: nil, home_region: nil, away: nil, travel: [], location: location_json(nil, nil),
          usual: nil, mine: [], sites: [], q: @q, site: nil, found: nil, groups: [], routes: [] }
      end

      def home_region(regions)
        usual = ActsAsTenant.without_tenant do
          ShuttleUsual.where(app_account_id: @account.id, client_id: regions.map { it.employer.client.id }).order(updated_at: :desc).pick(:client_id)
        end
        regions.find { it.employer.client.id == usual } || regions.min_by { it.employer.id }
      end

      # Metres from the phone to the region's nearest stop, when within REGION_M.
      def nearest(region)
        d = region.trips.flat_map(&:stops).filter_map { Geo.metres(@phone, [ it.lat, it.lng ]) if it.lat && it.lng }.min
        d if d && d <= REGION_M
      end

      def page(groups, group, regions, home, shown, here, from_location:)
        employer = shown.employer
        trips = shown.trips
        today = Time.zone.today
        usual = UsualOf.for(@account, employer.client)
        pins = ShuttlePin.where(app_account_id: @account.id, trip_id: trips.map(&:id)).pluck(:trip_id).to_set
        days = Days.batch(trips, today, today + NEXT_CHANGE_DAYS, resume_days: NEXT_CHANGE_DAYS)
        today_runs = TripOccurrence.where(trip_id: trips.map(&:id), date: today).visible.includes(:stop_events, :school_route, trip_run: :times, vehicle: :live_position)
                                   .order(:starts_at).to_a
        today_runs.each { |o| o.association(:trip).inversed_from(trips.find { it.id == o.trip_id }) }
        today_runs = today_runs.group_by(&:trip_id)
        cards = trips.map do |t|
          Card.new(trip: t, by: employer.company.name, days: days[t.id], today_runs: today_runs[t.id] || [], usual:, pinned: pins.include?(t.id), here:, now: @now)
        end
        json = cards.to_h { [ it.json[:id], it.json ] }
        @trips_by_id = trips.index_by(&:id)
        sites = json.values.map { it[:site] }.compact.uniq.sort_by(&:downcase)
        site = sites.find { it.casecmp?(@site.to_s) }
        {
          # The employer switch: each employer by its home link (other employers by their first link).
          employers: groups.map { |links| (links.equal?(group) ? home.employer : links.first).json },
          employer: employer.json, region: region_json(shown), home_region: region_json(home),
          away: shown == home ? nil : { from_location: },
          travel: shown == home ? regions.reject { it == home }.map { region_json(it) } : [],
          location: location_json(@phone, here), usual: usual_json(usual, trips),
          mine: mine(cards), sites:, q: @q, site:, found: found(json.values, site),
          groups: json.values.group_by { it[:site] }.sort_by { |k, _| k.to_s.downcase }.map { |k, rows| { site: k, route_ids: rows.pluck(:id) } },
          routes: json.values.sort_by { [ it[:route_label].downcase, it[:id] ] }
        }
      end

      def region_json(region)
        r = region.employer.region
        { employer_id: region.employer.id, code: r[:code], name: r[:name], by: r[:by], client: region.employer.client.name,
          sites: region.trips.map { Shuttles.route_site(it) }.compact.uniq.sort_by(&:downcase), routes: region.trips.size }
      end

      # given: the app sent a location; counts: it is inside the region on show (so "near you" works there).
      def location_json(phone, here) = { given: phone.present?, counts: here.present? }

      # Your Shuttles: the usual first, then pinned, then by distance; at most 5.
      def mine(cards)
        rows = cards.filter_map do |c|
          why = c.usual? ? "usual" : c.json[:pinned] ? "pinned" : c.distance_m && c.distance_m <= NEAR_M ? "near" : nil
          why && { id: c.json[:id], why:, distance_m: c.distance_m }
        end
        rows.sort_by { [ WHY_ORDER.index(it[:why]), it[:why] == "near" ? it[:distance_m] : 0, it[:id] ] }.first(MINE)
      end

      # Find a Route: by Going to site and / or a search on the label, name, either end, any stop (name or address).
      def found(cards, site)
        return unless @q || site

        cards.select do |c|
          (!site || c[:sites].include?(site) || c[:site] == site) && (!@q || search_text(c).any? { it.to_s.downcase.include?(@q) })
        end.map { it[:id] }
      end

      def search_text(card)
        [ card[:route_label], card[:name], card[:from], card[:to], *card[:stops], *@trips_by_id[card[:id]].stops.flat_map { [ it.return_name, it.address ] } ]
      end

      def usual_json(usual, trips)
        trip = trips.find { it.id == usual.trip_id }
        return unless usual.present? && trip

        run = trip.runs.find { it.id == usual.run_id }
        stop = trip.stops.find { it.id == usual.stop_id }
        { trip_id: trip.id, route: trip.title, route_label: Shuttles.route_label(trip), direction: usual.direction, run_id: usual.run_id, stop_id: usual.stop_id,
          time: Shuttles.hm(run&.start_time), stop: stop&.name }
      end
    end
  end
end
