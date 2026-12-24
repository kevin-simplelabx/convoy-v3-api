# Client Invoices > Create Draft (a billing entity's runs of a month) and Invoice Now (one trip, even before it runs);
# Bookings > Invoice Booking (V3 F2, after the trip per booking: the booking's runs up to today and its fees, terms from the
# booking's copy).
# One line per trip (its runs, period, quantity, unit price when every run costs the same) and one line per cancellation
# fee ("Cancellation fee, 15 Jan 08:30 trip, 50%, less than 48 hours before (title)": a run the client cancelled, or a
# booking cancellation's trip). Bill-to, terms and PO come from the client (or the site billed as its own entity); GST from Finance Settings.
module ClientInvoices
  class Draft < ApplicationService
    def initialize(client:, user:, site: nil, month: nil, trip: nil, booking: nil)
      @booking = booking
      @client = client
      @site = site
      @month = month&.beginning_of_month
      @trip = trip
      @user = user
    end

    def call
      entity = Billable.call(month: @month, trip: @trip, booking: @booking, client_id: @client.id).find { |e| e.key == [ @client.id, @site&.id ] }
      if entity.nil? || (entity.bill + entity.fees).empty?
        raise Error.new("Nothing to invoice for this booking yet: its trips are not done. Invoice it after the trips run", code: "nothing_to_invoice") if @booking

        raise Error.new("Nothing to invoice for #{@site&.name || @client.name}#{@month ? " in #{@month.strftime('%B %Y')}" : ''}. Pick another month, or wait until their trips are done", code: "nothing_to_invoice", field: (:month if @month))
      end

      settings = FinanceSetting.current
      ClientInvoice.transaction do
        dates = (entity.bill + entity.fees).map(&:date)
        invoice = ClientInvoice.create!(company_id: @client.company_id, client: @client, client_site: @site, trip: @trip, booking: @booking, created_by: @user,
                                        **bill_to, terms_days: @booking&.payment_terms_now || @client.terms_days,
                                        po: @booking&.po_number.presence,
                                        period_from: @month || dates.min, period_to: @month&.end_of_month || dates.max,
                                        gst_on: settings.gst_on, gst_rate: settings.gst_rate, gst_mode: settings.gst_mode)
        add_lines(invoice, entity)
        invoice.recalculate!
        invoice
      end
    end

    # Bill-to of a client, or of a site billed as its own entity (also Bookings::Invoicing).
    def self.bill_to(client, site)
      attention = (site || client).billing_contacts.to_a.find(&:attention)&.name
      if site
        { bill_to_name: site.billing_name, bill_to_uen: site.billing_uen, bill_to_address: site.billing_address, attention: }
      else
        { bill_to_name: client.bill_name, bill_to_uen: client.uen, bill_to_address: client.billing_address, attention: attention || client.contact_name }
      end
    end

    private

    def bill_to = self.class.bill_to(@client, @site)

    def add_lines(invoice, entity)
      position = 0
      entity.bill.group_by(&:trip).sort_by { |t, _| [ t.starts_on, t.id ] }.each { |trip, runs| add_line(invoice, trip, runs, position += 1) }
      entity.fees.sort_by { [ it.date, it.start_time.to_i ] }.each { add_fee_line(invoice, it, position += 1) }
    end

    def add_line(invoice, trip, runs, position)
      prices = runs.map { |o| o.price.to_d }.uniq
      dates = runs.map(&:date)
      period = dates.min == dates.max ? Company.date_text(dates.min) : "#{Company.date_text(dates.min)} to #{Company.date_text(dates.max)}"
      t = trip.decorate
      line = invoice.lines.create!(position:, source: "trip", trip:, ref: t.trip_id, period_text: period, quantity: runs.size,
                                   unit_price: prices.one? ? prices.first : nil, amount: runs.sum { |o| o.price.to_d },
                                   description: "#{trip.title} (#{trip.kind_name})",
                                   details: [ t.route_text.presence, t.vehicles_required_text.presence ].compact.join(" | "))
      runs.each do |o|
        line.runs.create!(occurrence_id: o.id, occurrence_date: o.date, start_time: o.start_time, trip_label: o.trip_label, amount: o.price,
                          split_share: o.split)
      end
    end

    # One cancellation fee: the line text says the trip, the tier and the title; its run (or booking item) is billed once.
    def add_fee_line(invoice, fee, position)
      line = invoice.lines.create!(position:, source: "late_cancel", trip: fee.trip, ref: fee.trip&.decorate&.trip_id || fee.item&.cancellation&.booking&.number,
                                   period_text: Company.date_text(fee.date), quantity: 1, unit_price: fee.amount, amount: fee.amount,
                                   description: fee.line_text, details: fee.trip&.decorate&.route_text.presence)
      line.runs.create!(occurrence_id: fee.occ&.id, occurrence_date: fee.occ&.date, booking_cancellation_item: fee.item, start_time: fee.start_time,
                        trip_label: fee.trip_label, amount: fee.amount, fee_text: fee.text, cancelled_hours_before: fee.hours_before,
                        split_share: fee.split || false)
    end
  end
end
