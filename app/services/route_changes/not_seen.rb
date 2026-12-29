# The changes the office must chase (V9-D2; prototype route-change.js `chase`): from 5 PM the day before the first day, or as soon as the driver
# was told when that is later, until the trip starts; the driver has not tapped Got It and was not marked as told. Each driver counts alone; a
# replaced driver's is the new driver's to see.
#   NotSeen.call(scope) → [Late]: day (FirstDays::Day), runs [each driver's first run], since
module RouteChanges
  class NotSeen < ApplicationService
    Late = Data.define(:day, :runs, :since) do
      delegate :id, :title, :date, :change, to: :day

      # "St. Stephen's PM changes tomorrow"
      def message(today = Date.current) = "#{title} changes #{date == today ? 'today' : 'tomorrow'}"
      # "Ahmad bin Rahman has not seen the changes"
      def why = "#{drivers.map { it[:name] }.to_sentence} #{drivers.one? ? 'has' : 'have'} not seen the changes"
      def drivers = runs.map { it.decorate.driver_info.slice(:kind, :id, :name, :phone) }
      def client = change.client_info
    end

    def self.of_user(user) = RouteChange.where(created_by_id: [ user.id, nil ])

    # Trips the client is on (its own or one of several), and the routes of its schools. client_id nil: a school that is no client.
    def self.of_client(client_id, school_ids)
      routes = SchoolRoute.joins(:plan).where(school_plans: { school_id: school_ids }).select(:id)
      return RouteChange.where(school_route_id: routes) if client_id.nil?

      RouteChange.where(trip_id: TripParty.where(client_id:).select(:trip_id)).or(RouteChange.where(school_route_id: routes))
    end

    def initialize(scope, now: Time.current)
      @scope = scope
      @now = now
    end

    def call
      FirstDays.call(@scope, @now.to_date..@now.to_date + 1).filter_map do |day|
        next if @now < day.chase_from

        runs = NotSeen.late_runs(day, @now)
        Late.new(day:, runs:, since: day.chase_from) if runs.any?
      end
    end

    # The first run each driver still has to start with a change they do not know.
    def self.late_runs(day, now)
      day.members.filter_map do |member, runs|
        first = NotSeen.first_run(day, runs)
        first if !day.knows?(member) && first.status == "scheduled" && first.started_at.nil? && first.starts_at > now
      end
    end

    # A driver's first run with the change: not one that had left before they were told.
    def self.first_run(day, runs) = runs.find { it.starts_at > day.at } || runs.last
  end
end
