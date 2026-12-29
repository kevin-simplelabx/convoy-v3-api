# What the public booking page shows (V7-E2, GET /public/booking_forms/:slug): the company's name and logo, whether the
# form is open, and while it is open (or for a signed-in preview by the company) the vehicle types offered, whether the
# estimate shows and the form's limits. Never anything about the company's clients, bookings or rate card lines.
module PublicBookingForms
  class Page
    # Limits of the form (Booking Form.dc.html check / addFiles / addStop / copy); PublicBookingForms::Submit applies them.
    LIMITS = { max_days: Booking::MAX_DAYS, max_days_after_first: 9, max_trips_a_day: Booking::MAX_TRIPS_A_DAY,
               max_stops: BookingTrip::MAX_STOPS, max_vehicles_a_type: 10, max_vehicles_a_trip: BookingTrip::MAX_VEHICLES,
               max_files: 5, max_file_mb: 5, file_types: DocumentUploader.new.extension_allowlist }.freeze
    # Luggage by size (the prototype's LUG), as the trip fields the request takes.
    LUGGAGE = [ [ "luggage_cabin", "Cabin", "About 20 in" ], [ "luggage_medium", "Medium", "24 in" ], [ "luggage_large", "Large", "28 in" ],
                [ "luggage_extra_large", "Extra Large", "30 in" ], [ "luggage_oversized", "Oversized", "Golf bag, bicycle" ] ]
              .map { |key, label, size| { key:, label:, size: } }.freeze

    def initialize(form, preview: false)
      @form = form
      @preview = preview
      @company = form.company.decorate
    end

    def to_h
      base = { slug: @form.slug, company: company, enabled: @form.enabled, preview: @preview }
      return base.merge(closed: closed) unless open?

      settings = Settings.new(@form)
      priced = @form.show_estimate ? settings.priced_ids(settings.card) : []
      types = settings.types.select { settings.vehicle_type_ids.include?(it.id) }
      base.merge(closed: nil, show_estimate: @form.show_estimate, limits: LIMITS, luggage_sizes: LUGGAGE,
                 vehicle_types: types.map { |t| t.brief.merge(priced: (priced.include?(t.id) if @form.show_estimate)) },
                 preview_text: (preview_text if @preview))
    end

    def open? = @form.enabled || @preview

    private

    def company
      name = @company.display_name
      { name:, initials: (name.scan(/[A-Z]/).first(2).join.presence || name[0].to_s.upcase), logo: @company.logo_info, time_format: @company.time_format }
    end

    def closed = { title: "Online booking is closed", text: "Please contact #{@company.display_name} directly." }

    def preview_text
      "Preview. Requests sent from here are not saved.#{' The form is closed to the public until you turn it on.' unless @form.enabled}"
    end
  end
end
