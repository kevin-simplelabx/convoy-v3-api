# Boarded / alighted alerts of School Bus children linked to a Family, written by Occurrences::MarkPassengers after the
# driver (or the office) ticks them. Morning: boarded at the child's stop (tap opens Live Tracking), alighted = arrived at
# school; afternoon: boarded at school, alighted = dropped off at the stop. Once per child, run and state.
#   Attendance.call(occ:, marks: [[rid, "boarded" | "alighted"]])
module ConvoyApp
  module Alerts
    class Attendance < ApplicationService
      def initialize(occ:, marks:)
        @occ = occ
        @marks = marks
      end

      def call
        route = @occ.school_route
        return 0 if route.nil? || @marks.empty?

        school = route.plan.school
        kids = Alerts.kids(@marks.map { [ school.id, it.first ] })
        return 0 if kids.empty?

        stops = SchoolRouteStop.where(school_route_id: route.id).includes(:riders).to_a
        @am = route.plan.session == "am"
        @names = stops.map(&:name) + [ school.name ] # by point position (Occurrences::Stops: the school is the last position)
        plate = @occ.vehicle&.plate
        Alerts.write(@marks.flat_map do |rid, state, position|
          kid = kids[[ school.id, rid ]] or next []
          index = stops.index { |s| s.riders.any? { it.rid == rid } }
          stop = index && stops[index].name
          name = kid.dependant.name
          other = other_point(state, index, position)
          title, body = if state == "boarded"
                          [ "#{name} boarded", "Boarded #{"Bus #{plate} " if plate}at #{other || (@am ? stop : school.name)}." ]
          elsif other
                          [ "#{name} alighted", "Got off at #{other}." ]
          else
                          [ "#{name} alighted", @am ? "Arrived at #{school.name}." : "Dropped off at #{stop}." ]
          end
          Alerts.rows_for(kid.account_ids, kind: "school_#{state}", title:, body:, company_id: @occ.company_id, occurrence_id: @occ.id,
                                           occurrence_date: @occ.date, dependant_id: kid.dependant.id, target: (@am && state == "boarded" ? "live" : nil),
                                           target_id: (@am && state == "boarded" ? kid.dependant.id : nil), dedupe_key: "school:#{state}:#{@occ.id}:#{@occ.date}:#{rid}")
        end)
      end

      private

      # "Blk 210 Bedok (not the usual stop)" when the child was ticked at a point that is not their own, else nil.
      def other_point(state, index, position)
        return if position.nil? || index.nil?

        school = @names.size - 1
        usual = (state == "boarded") == @am ? index : school
        return if position == usual

        name = @names[position] or return
        "#{name} (not the usual #{position == school ? 'point' : 'stop'})"
      end
    end
  end
end
