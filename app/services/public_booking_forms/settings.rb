# What the settings page shows (V7-E1): the form, the card that prices it, and per vehicle type and card which types have
# a price. Until types are saved, the ones priced on the card are offered. Types the company turned off are never offered.
module PublicBookingForms
  class Settings
    attr_reader :form

    def initialize(form)
      @form = form
    end

    def card = @card ||= form.card && cards.find { |c| c.id == form.card.id }

    def cards = @cards ||= RateCard.active.includes(periods: :rates).order(default_card: :desc, name: :asc).to_a

    def types = @types ||= VehicleType.enabled_for(form.company).to_a

    def priced_ids(rate_card)
      return [] if rate_card.nil?

      pricer = RateCards::Pricer.new(rate_card)
      types.select { |t| pricer.priced?(t) }.map(&:id)
    end

    def vehicle_type_ids
      @vehicle_type_ids ||= begin
        saved = form.offered_types.map(&:vehicle_type_id)
        saved.any? ? types.map(&:id) & saved : priced_ids(card)
      end
    end

    # Requests that came through the form ("N requests received so far").
    def requests_count = Booking.where(source: "public").count
  end
end
