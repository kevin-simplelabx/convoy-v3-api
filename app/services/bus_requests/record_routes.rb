# The route changes (V9-R3) of a request just written into the route plans (V9-E2 / E3): one per route whose riders, stops or times
# changed, with who is told when. Inside the transaction of the plan change: the runs of these routes follow at once (the
# others with the plan's re-sync), as the drivers and the time to tell them are read from the runs. An error here takes the plan
# change and the request back with it.
module BusRequests
  class RecordRoutes < ApplicationService
    # routes: [Plans::ApplyChange::Changed], later: plans after it that changed too.
    def initialize(req, routes, later:, from:, user:)
      @req = req
      @routes = routes
      @later = later
      @from = [ from, Date.current ].max
      @user = user
    end

    def call
      return if @routes.empty?

      bell = DriverApp::RunNotifications.new
      Occurrences::Sync.call(routes: @routes.flat_map { [ it.id, it.old_id ] }.compact, from: @from, bell:)
      changes = @routes.filter_map { record(it) }
      rebase
      @req.route_changes = @req.route_changes.to_a | changes
      bell.flush # after the changes: a driver they will tell is not told twice
      changes.each { RouteChanges::Tell.later(it) }
    end

    private

    def record(changed)
      RouteChanges::Record.call(source: "bus_request", school_route: SchoolRoute.includes(plan: :school).find(changed.id), base: changed.base, from: @from, user: @user,
                                bus_request: @req, tell: Telling.of(@req))
    end

    # A change waiting on a later version of the plan started from routes without this one: its snapshot is the route as it runs
    # the day before, so its people do not hear of this change again.
    def rebase
      RouteChange.driver_waiting.where(school_route_id: SchoolRoute.where(school_plan_id: @later.map(&:id)).select(:id)).includes(school_route: :plan).find_each do |c|
        plan = c.school_route.plan
        before = SchoolRoute.joins(:plan).find_by(number: c.school_route.number, school_plans: { school_id: plan.school_id, session: plan.session, in_use: true, effective_to: c.from_on - 1 })
        c.update!(base: RouteChanges::Shape.of_route(before, c.from_on)) if before
      end
    end
  end
end
