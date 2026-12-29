# Accept new requests (one with a final quote and start date, or many at the Bus Fares quote), or Re-offer a lapsed one:
# Accepted with the confirm hours of the year's registration to pay, the seat held where Route Fit places the child,
# and the first invoice (the start's billing period at the final quote, due when the offer ends). A new child joins
# the rider list (Unpaid) and a family. Re-offer keeps the quote and the invoice number.
module BusRequests
  class Accept < ApplicationService
    ELIGIBLE = [ "Requested", "Under Review", "Waitlisted", "Lapsed" ].freeze

    def initialize(reqs, user:, reoffer: false, quote: nil)
      @reqs = reqs
      @user = user
      @reoffer = reoffer
      @quote = quote
    end

    def call
      list = @reqs.select { it.kind == "new" && (@reoffer ? it.live_status == "Lapsed" : ELIGIBLE.include?(it.live_status)) }
      raise Error, (@reoffer ? "Only a lapsed offer can be sent again" : "None of the ticked requests can be accepted. Tick requests that are waiting for a decision") if list.empty?
      raise Error.new("The fare and start can be changed for one request at a time. Accept one request", field: @quote.key?(:amount) ? :amount : :start_on) if @quote && list.size > 1
      if (gone = list.find { it.household&.discarded? })
        raise Error, "#{gone.child_name}'s Family was deleted in the Convoy App. This request can't be accepted"
      end

      check = Check.new(list.first.school)
      settings = FinanceSetting.current
      now = Time.current
      ApplicationRecord.transaction { list.each { accept(it, check, settings, now) } }
      list
    end

    private

    def accept(req, check, settings, now)
      base = Fare.base(req)
      start = quote_start(req, base)
      req.log!("Start date moved from #{fmt(req.start_on)} to #{fmt(start)}", by: @user, at: now) if start && start != req.start_on
      req.start_on = start if start
      fare = @reoffer && req.offer ? req.offer.slice(:amount, :base, :unit, :note, :reason, :different_stops) : fare_of(req, base)
      hours = req.academic_year&.registration&.confirm_hours || 48
      req.offer!(**fare.symbolize_keys, from_on: req.start_on, offered_by: @user, offered_at: now, answer_by: now + hours.hours)
      req.update!(status: "Accepted", reason: nil, family: SchoolBills::FirstDetails.family_of(req))
      req.places.delete_all
      check.places(req).each { req.places.create!(it) }
      bill = write_bill(req, settings, now)
      note = req.offer.note ? " (#{req.offer.note})" : ""
      req.log!("#{@reoffer ? 'Offer sent again' : 'Accepted'} at S$#{format('%.2f', req.offer.amount)} a #{req.offer.unit}#{note}. " \
               "First invoice #{bill.number} sent. Parent has #{hours} hours to pay", by: @user, at: now)
      Link.call(req, user: @user) unless req.renew || req.school_rider
    end

    def fare_of(req, base)
      amount = @quote ? @quote[:amount].to_d : base[:amount].to_d
      raise Error, "#{req.child_name} has no fare from Bus Fares. Accept this request on its own and enter the fare" unless amount.positive?

      { amount:, base: base[:amount], unit: base[:unit], note: @quote&.dig(:note).presence, different_stops: base[:quote]&.rule }
    end

    # The start the admin picked (checked against what the family asked), and a note when the fare differs or the start is later.
    def quote_start(req, base)
      return unless @quote

      amount = @quote[:amount].to_s.gsub(/[^\d.]/, "").to_d
      raise Error.new("Enter the monthly fare, more than 0", field: :amount) unless amount.positive?

      start = @quote[:start_on].presence && Date.parse(@quote[:start_on].to_s)
      raise Error.new("Pick the start date", field: :start_on) unless start

      err = BusRequests.start_error(req, start)
      raise Error.new(err, field: :start_on) if err

      diff = amount != base[:amount].to_d
      late = BusRequests.start_late?(req, start)
      if (diff || late) && @quote[:note].to_s.strip.empty?
        why = diff && late ? "the fare differs and the start is later than asked" : diff ? "the fare differs from Bus Fares" : "the start is later than they asked"
        raise Error.new("Add a note for the parent: #{why}", field: :note)
      end
      @quote = @quote.merge(amount:, note: (diff || late) ? @quote[:note].to_s.strip : nil)
      start
    rescue Date::Error
      raise Error.new("Pick the start date", field: :start_on)
    end

    def write_bill(req, settings, now)
      bill = req.first_bill || req.build_first_bill(school: req.school, kind: "first", number: Finance::Numbering.next!("inv", settings:), created_by: @user,
                                                        issued_by: @user, issued_at: now)
      split = FinanceSetting.split(req.offer.amount, on: settings.gst_on?, rate: settings.gst_rate, mode: settings.gst_mode)
      period = Fare.first_period(req)
      bill.update!(academic_year: req.academic_year, family: req.family, school_rider: req.school_rider, status: "issued", bill_to: req.parent_name,
                   period_label: period[:label], period_starts_on: period[:starts_on], issued_on: now.to_date, due_at: req.offer.answer_by, due_on: req.offer.answer_by.to_date,
                   subtotal: split[:sub], gst_rate: settings.gst_on? ? settings.gst_rate : 0, gst_amount: split[:gst], total: split[:total])
      SchoolBills::FirstDetails.call(bill, req)
      SchoolBills::Emails.issued([ bill ])
      bill
    end

    def fmt(d) = Company.date_text(d)
  end
end
