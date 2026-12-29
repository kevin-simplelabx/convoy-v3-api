# Convoy App › Request School Bus › Review and Estimated Fare: the fare a child would pay, from the school's real Bus Fares
# (SchoolFares::Calculator, the same fare as the Convoy OS quote and Family Bills): for the pick-up point (the drop-off point
# for afternoon only, both when they differ: the school's rule), for the billing period the start falls in, two ways or one
# way; plus the CCA bus when the table charges it per billing period (the calculator's fee). Per-ride CCA is booked week by week
# instead. shown = false when the year's registration hides fares from parents (pass registration:).
# agreed: the fare agreed with the parent instead of Bus Fares, when it still applies. Call inside the school's company.
module ConvoyApp
  module Parents
    class Estimate < ApplicationService
      # point / dropoff: { postal:, lat:, lng: } or a SchoolFares::Place; no dropoff = the same place.
      def initialize(school:, year:, point:, am:, pm:, cca:, start_on:, dropoff: nil, registration: nil, cca_from: nil, agreed: nil)
        @school = school
        @year = year
        @pickup = SchoolFares::Place.of(point || {})
        @dropoff = dropoff ? SchoolFares::Place.of(dropoff) : @pickup
        @sessions = [ ("am" if am), ("pm" if pm) ].compact
        @cca = cca
        @cca_from = cca_from
        @agreed = agreed
        @start_on = start_on
        @registration = registration
      end

      # { shown:, amount: (fare + CCA of the first bill, nil when no Bus Fares apply), fare:, cca: (a bill), cca_later: (the CCA bus starts after the
      # first bill, so amount leaves it out), cca_per_ride:, unit:, km:, rule_text:, rule:, text: }
      def call
        table = SchoolFares.table_for(@school, @year)
        calc = table && SchoolFares::Calculator.new(table, @school)
        quote = calc&.quote(pickup: @pickup, dropoff: @dropoff, sessions: @sessions, on: @start_on, year: @year, cca: @cca, cca_from: @cca_from, agreed: @agreed)
        later = quote&.cca&.zero? || false
        { shown: @registration.nil? || @registration.show_fare, amount: quote&.amount&.round(2), fare: quote&.fare,
          cca: later ? calc.cca_fee(quote.tier_index, @sessions, from: @cca_from).find(&:positive?) : quote&.cca, cca_later: later,
          cca_per_ride: (@cca ? self.class.per_ride(table) : nil), unit: SchoolFares.unit(table, @year), km: quote&.km&.to_d, rule_text: quote&.rule_text, rule: quote&.rule,
          text: text(quote) }
      end

      # CCA charged per ride (booked week by week in CCA Bus), as CcaRides.fares_price.
      def self.per_ride(table)
        table&.cca_on && table.cca_per == "trip" && table.cca_price == "fixed" && table.cca_fixed.to_d.positive? ? table.cca_fixed.to_d : nil
      end

      private

      def text(quote)
        return "The fare comes with the transport company's quote" unless quote

        way = @sessions.size == 2 ? "two ways" : "one way"
        [ ("About #{quote.km} km from school" if quote.km), "#{way} S$#{format('%.2f', quote.fare)} a #{quote.unit}", quote.rule_text ].compact.join(" | ")
      end
    end
  end
end
