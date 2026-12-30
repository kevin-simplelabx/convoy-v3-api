# Route plans whose figures a confirmed bus request left behind (WIP 7): before e9de604 Plans::ApplyChange kept the Summary of
# the plan it changed (a split's copy had its original's), before 4d4d758 a route's span when it moved its times, and until
# 30/12 a route's fill when its riders changed. Looks at the plans in use of every school / session with such a change, for
# the current company: riders and fill from the route's riders (also left behind by seeds 99d / 99zv before 30/12), each stop's riders, the span from its times when they are no longer the engine's
# (or there is no engine route), and the Summary from the routes, as ApplyChange works them out now. apply: false reads only.
module Plans
  class StaleFigures < ApplicationService
    Row = Data.define(:plan_id, :school, :plan, :what) do
      def to_s = "#{school} | #{plan} (##{plan_id}) | #{what.join('; ')}"
    end
    FIGURES = %w[riders assigned unassigned routes avgJourney maxJourney avgFill].freeze

    def initialize(apply: false)
      @apply = apply
    end

    def call
      pairs = SchoolPlanChange.joins(:school_plan).distinct.pluck("school_plans.school_id", "school_plans.session")
      return [] if pairs.empty?

      plans = pairs.flat_map { |school_id, session| SchoolPlan.where(school_id:, session:, in_use: true).where.not(summary: nil).to_a }
      @recounted = []
      rows = SchoolPlan.where(id: plans.map(&:id)).includes(:school, routes: [ :riders, { stops: :riders } ]).order(:school_id, :session, :effective_from).filter_map { check(it) }
      # A run's pax is its route's riders_count: the runs of a recounted route are synced again, from today.
      Occurrences::Sync.call(routes: @recounted, from: Date.current) if @apply && @recounted.any?
      rows
    end

    private

    def check(plan)
      what = []
      plan.routes.each do |r|
        want = { riders_count: r.riders.size }
        want[:fill] = (want[:riders_count].to_f / r.student_seats).round(4) if r.student_seats.to_i.positive?
        want[:span_seconds] = (r.end_time - r.start_time) * 60 if r.start_time && r.end_time && r.span_seconds && !engine_times?(r)
        diff = want.reject { |k, v| r[k].to_d == v.to_d }
        next if diff.empty?

        what << "#{r.label}: #{diff.map { |k, v| "#{k} #{r[k].to_f} → #{v.to_f}" }.join(', ')}"
        r.assign_attributes(diff) # the Summary below counts the corrected route, also when nothing is written
        r.save! if @apply
        @recounted << r.id if diff.key?(:riders_count)
      end
      plan.routes.flat_map(&:stops).each do |s|
        next if s.riders_count == s.riders.size

        what << "#{s.route.label} #{s.name}: riders_count #{s.riders_count} → #{s.riders.size}"
        s.update!(riders_count: s.riders.size) if @apply
      end
      now = Plans.summary(plan, plan.unassigned)
      old = plan.summary.slice(*FIGURES)
      fresh = JSON.parse(now.slice(*FIGURES).to_json)
      changed = FIGURES.reject { old[it].to_f.round(4) == fresh[it].to_f.round(4) }
      what << "Summary #{changed.map { "#{it} #{old[it].to_f.round(2)} → #{fresh[it].to_f.round(2)}" }.join(', ')}" if changed.any?
      return if what.empty?

      plan.update!(summary: now) if @apply && changed.any?
      Row.new(plan.id, plan.school.name, plan.name, what)
    end

    # The route still runs at the engine's times, so the engine's span (it may count more than end - start) stands.
    def engine_times?(route)
      er = route.engine_route or return false
      at = SchoolRoute.new(start_time: er["startT"], end_time: er["endT"])
      at.start_time == route.start_time && at.end_time == route.end_time
    end
  end
end
