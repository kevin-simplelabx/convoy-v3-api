# Convoy App › Request School Bus › Review and Estimated Fare: the fare a child would pay, from the school's real Bus Fares
# (SchoolFares::Calculator, the same fare as the Convoy OS quote and Family Bills): for the pick-up point (the drop-off point
# for afternoon only, both when they differ: the school's rule), for the billing period the start falls in, two ways or one
# way; plus the CCA bus when the table charges it per billing period (an annual fee split over the periods). Per-ride CCA is
# booked week by week instead. shown = false when the year's registration hides fares from parents (pass registration:).
# Call inside the school's company.
module ConvoyApp
  module Parents
    class Estimate < ApplicationService
      # point / dropoff: { postal:, lat:, lng: } or a SchoolFares::Place; no dropoff = the same place.
      def initialize(school:, year:, point:, am:, pm:, cca:, start_on:, dropoff: nil, registration: nil)
        @school = school
        @year = year
        @pickup = SchoolFares::Place.of(point || {})
        @dropoff = dropoff ? SchoolFares::Place.of(dropoff) : @pickup
        @sessions = [ ("am" if am), ("pm" if pm) ].compact
        @cca = cca
        @start_on = start_on
        @registration = registration
      end

      # { shown:, amount: (fare + CCA, nil when no Bus Fares apply), fare:, cca:, cca_per_ride:, unit:, km:, rule_text:, text: }
      def call
        table = SchoolFares.table_for(@school, @year)
        calc = table && SchoolFares::Calculator.new(table, @school)
        quote = calc&.quote(pickup: @pickup, dropoff: @dropoff, sessions: @sessions, on: @start_on, year: @year)
        cca = quote && @cca ? cca_amount(table, calc, quote.tier_index) : nil
        fare = quote&.amount
        { shown: @registration.nil? || @registration.show_fare, amount: fare && (fare + cca.to_d).round(2), fare:, cca:,
          cca_per_ride: (@cca ? self.class.per_ride(table) : nil), unit: SchoolFares.unit(table, @year), km: quote&.km&.to_d, rule_text: quote&.rule_text,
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
        [ ("About #{quote.km} km from school" if quote.km), "#{way} S$#{format('%.2f', quote.amount)} a #{quote.unit}", quote.rule_text ].compact.join(" | ")
      end

      # The CCA bus a billing period: the table's fixed annual CCA fee (or the tier's), split equally over the periods
      # or by their CCA days, for the period the start falls in.
      def cca_amount(table, calc, tier)
        return unless table.cca_on && table.cca_per == "period"

        annual = table.cca_price == "tier" ? calc.tiers[tier].cca_fare : table.cca_fixed
        return unless annual.to_d.positive?

        periods = calc.periods
        weights = table.cca_split == "days" && periods.sum { it[:cca_days].to_i }.positive? ? periods.map { it[:cca_days].to_i } : periods.map { 1 }
        (annual.to_d * weights[calc.period_index(@start_on)] / weights.sum).round(2)
      end
    end
  end
end
