# Child My Stops (V2 `v.kidStops`, `kd.stops`): one card per place, from the child's routes on their next bus day.
#   home    the morning stop (the afternoon stop for a child with no morning bus): get on in the morning, get off after school
#   school  the school bus bay (C5 Schools::BusBay.app_card): get off in the morning, get on after school
# Each card: name, where to wait, photos (the transport company's, never a parent's waiting one), the two times, lat / lng
# (Open in Maps) and Street View. Only the child's own stops.
module ConvoyApp
  module Child
    class Stops < ApplicationService
      FOOTER = "Stop changed? Your parent and the bus company will tell you. Photos are from the bus company.".freeze

      def initialize(session:)
        @child = session.dependant
      end

      def call
        stops = Child.with_ride(@child) do |ride, _company|
          am = ride.place("am")
          pm = ride.place("pm")
          next [] unless am || pm

          [ home(am, pm), school(ride.school, am, pm) ]
        end
        { stops: stops || [], footer: FOOTER }
      end

      private

      def home(am, pm)
        stop = (am || pm)[:stop]
        point = stop.stop_point
        times = []
        times << { label: "Morning | get on", value: stop_hm(am[:stop]) } if am
        times << { label: "Afternoon | get off", value: about(stop_hm(pm[:stop])) } if pm
        { kind: "home", label: "Home stop", text: "Get on in the morning, get off in the afternoon", name: stop.name,
          where_to_wait: point&.description, photos: point&.photo.present? ? [ point.decorate.photo_info ] : [],
          lat: stop.lat&.to_f, lng: stop.lng&.to_f, street_view_url: point&.street_view_url, times: }
      end

      def school(school, am, pm)
        bay = Schools::BusBay.app_card(school)
        times = []
        times << { label: "Morning | get off", value: about(TimeText.hm(am[:route].end_time)) } if am
        times << { label: "After school | get on", value: TimeText.hm(pm[:route].start_time) } if pm
        { kind: "school", label: "At school", text: "Get off in the morning, get on after school", name: bay[:name], where_to_wait: bay[:where_to_wait],
          photos: bay[:photos], lat: school.lat&.to_f, lng: school.lng&.to_f, street_view_url: bay[:street_view_url], times: }
      end

      def stop_hm(stop) = TimeText.hm(stop&.scheduled_time)
      def about(hm) = hm && "about #{hm}"
    end
  end
end
