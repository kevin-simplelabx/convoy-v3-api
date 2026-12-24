# Send Request on the public booking page (V7-E2, POST /public/booking_forms/:slug/requests). Checks what the page checks
# (Booking Form.dc.html check / bad1 / addFiles), then saves a booking with source public and no client (V7-R8c) through
# Bookings::Save, priced on the form's card and limited to the vehicle types offered; files go on the booking (CarrierWave);
# the company's coordinators get the bell line "New booking" and the requester an email copy (Bookings::Emails).
# The office picks the client in Edit Booking before it can approve (client_required).
# preview: a signed-in preview by the company: everything is checked, nothing is saved, sent or stored.
module PublicBookingForms
  class Submit < ApplicationService
    MAX_FILES = Page::LIMITS[:max_files]
    MAX_FILE = Page::LIMITS[:max_file_mb].megabytes
    # What a file must really be (read from its bytes, not its name or the browser's word): PDF, picture, spreadsheet,
    # Word or plain text. A web page renamed to .pdf is refused.
    FILE_TYPES = %w[application/pdf image/jpeg image/png image/webp image/heic image/heif text/csv text/plain application/vnd.ms-excel
                    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet application/msword application/x-ole-storage
                    application/vnd.openxmlformats-officedocument.wordprocessingml.document].freeze
    EMAIL = /\A[^\s@]+@[^\s@]+\.[^\s@]+\z/
    Result = Data.define(:booking, :reference, :email, :preview)

    def initialize(form:, params:, files: [], preview: false)
      @form = form
      @params = params.to_h.deep_symbolize_keys
      @files = Array(files).compact_blank
      @preview = preview
    end

    def call
      raise Error.new("Online booking is closed. Please contact #{company} directly", code: "form_closed") unless @form.enabled || @preview

      check_days
      check_contact
      text = RequestParams.too_long(@params) and raise Error.new(text, code: "too_long")
      check_files
      booking = nil
      Booking.transaction do
        booking = Bookings::Save.call(booking: Booking.new, params: request_params, actor: nil, source: "public",
                                      pricer: Estimate.pricer(@form))
        raise ActiveRecord::Rollback if @preview

        @files.each { booking.attachments.new(file: it).save! }
        tell(booking)
      end
      Result.new(booking: (booking unless @preview), reference: (booking.number unless @preview), email: @params[:coordinator_email].to_s.strip,
                 preview: @preview)
    end

    private

    def company = @form.company.decorate.display_name

    # Days: from today, no date twice, all within 10 days of the first (the prototype: last <= first + 9).
    def check_days
      days = Array(@params[:days])
      raise Error, "Add at least one day" if days.empty?
      raise Error, "Up to #{Booking::MAX_DAYS} days" if days.size > Booking::MAX_DAYS

      dates = days.map { parse_date(it[:date]) }
      raise Error, "Pick a date from today" if dates.any? { it.nil? || it < Date.current }
      raise Error, "Two days have the same date. Put their trips under one day" if dates.uniq.size < dates.size
      raise Error, "Keep all days within 10 days. Send a second request for later dates" if (dates.max - dates.min).to_i > Page::LIMITS[:max_days_after_first]

      offered = Settings.new(@form).vehicle_type_ids
      days.each_with_index do |day, di|
        trips = Array(day[:trips])
        raise Error, "Up to #{Booking::MAX_TRIPS_A_DAY} trips a day" if trips.size > Booking::MAX_TRIPS_A_DAY

        trips.each_with_index { |trip, ti| check_trip(trip, offered, days.size > 1 || trips.size > 1 ? where(days.size, di, ti) : "") }
      end
    end

    def where(day_count, day_index, trip_index) = "#{"Day #{day_index + 1}, " if day_count > 1}Trip #{trip_index + 1}: "

    # Passengers and vehicles of the types offered; the rest (time, points, return, hours) is checked by Bookings::Save.
    def check_trip(trip, offered, at)
      raise Error, "#{at}#{at.empty? ? 'Enter' : 'enter'} how many passengers" unless trip[:pax].to_i.positive?

      vehicles = Array(trip[:vehicles]).select { it[:count].to_i.positive? }
      raise Error, "#{at}#{at.empty? ? 'Pick' : 'pick'} a vehicle" if vehicles.empty?
      raise Error, "#{at}pick vehicle types from the list" unless vehicles.all? { offered.include?(it[:vehicle_type_id].to_i) }
      raise Error, "#{at}up to #{Page::LIMITS[:max_vehicles_a_type]} of each vehicle" if vehicles.any? { it[:count].to_i > Page::LIMITS[:max_vehicles_a_type] }
    end

    def check_contact
      raise Error, "Enter your name" if @params[:coordinator_name].to_s.strip.empty?
      raise Error, "Enter your mobile number" if @params[:coordinator_phone].to_s.gsub(/\D/, "").length < 7
      raise Error, "Enter your email" unless @params[:coordinator_email].to_s.strip.match?(EMAIL)
    end

    def check_files
      raise Error, "Up to #{MAX_FILES} files" if @files.size > MAX_FILES

      @files.each do |file|
        raise Error, "Send each file as a file" unless file.respond_to?(:original_filename) && file.respond_to?(:size)
        raise Error, "#{file.original_filename} is over #{Page::LIMITS[:max_file_mb]} MB" if file.size > MAX_FILE
        raise Error, "#{file.original_filename}: send a PDF, picture, spreadsheet, Word or text file" unless allowed?(file)
      end
    end

    def allowed?(file)
      ext = File.extname(file.original_filename.to_s).delete(".").downcase
      return false unless Page::LIMITS[:file_types].include?(ext)

      type = Marcel::MimeType.for(file.to_io, name: file.original_filename.to_s)
      file.rewind if file.respond_to?(:rewind)
      FILE_TYPES.include?(type)
    end

    # The request as Bookings::Save takes it: text trimmed, and the contact on the day is the requester unless the trip
    # names someone else (the prototype's save1).
    def request_params
      p = @params.slice(*RequestParams::BOOKING_FIELDS).transform_values { it.is_a?(String) ? it.strip : it }
      days = Array(@params[:days]).map do |day|
        { date: day[:date], trips: Array(day[:trips]).map { |t| with_contact(t.slice(*RequestParams::TRIP_FIELDS, :points, :back_points, :vehicles), p) } }
      end
      p.merge(days:)
    end

    def with_contact(trip, booking)
      trip = trip.merge(flight_number: trip[:flight_number].to_s.upcase.strip.presence) if trip.key?(:flight_number)
      trip[:contact_name] = booking[:coordinator_name] if trip[:contact_name].to_s.strip.empty?
      trip[:contact_phone] = booking[:coordinator_phone] if trip[:contact_phone].to_s.strip.empty?
      trip
    end

    def tell(booking)
      who = [ booking.coordinator_name, booking.coordinator_org.presence ].compact
      Bookings::Notify.call(booking:, kind: "new_booking", actor_name: booking.coordinator_name,
                            message: "New booking request from #{who.first}#{" (#{who.last})" if who.size > 1} on the public form")
      Bookings::Emails.public_request(booking)
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end
  end
end
