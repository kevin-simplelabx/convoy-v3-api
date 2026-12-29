# Accept new requests (one reviewed on the map, with a final quote, start date and the buses picked, or many at the Bus Fares quote
# and the best bus), or Re-offer a lapsed one: Accepted with the confirm hours of the year's registration to pay, the seat
# held on the bus of each session (Picks), and the first invoice (the start's billing period at the final quote, due when the
# offer ends). A new child joins the rider list (Unpaid) and a family; the route plans change once that invoice is paid
# (RecordPayment). When the school pays for the bus there is no invoice to wait for: Active at once, and into the route plans.
# Re-offer keeps the quote, the invoice number and, while it can take the child, the bus.
module BusRequests
  class Accept < ApplicationService
    ELIGIBLE = [ "Requested", "Under Review", "Waitlisted", "Lapsed" ].freeze

    # quote: { amount:, note:, reason:, start_on: } of one request; pick / stop: see Picks; tell: see Telling.
    def initialize(reqs, user:, reoffer: false, quote: nil, pick: nil, stop: nil, tell: nil)
      @reqs = reqs
      @user = user
      @reoffer = reoffer
      @quote = quote
      @pick = pick
      @stop = stop
      @tell = tell
      @no_bus = {}
    end

    # Accepted without a bus for these sessions (many at once): { request => ["AM"] }.
    attr_reader :no_bus

    def call
      list = @reqs.select { it.kind == "new" && (@reoffer ? it.live_status == "Lapsed" : ELIGIBLE.include?(it.live_status)) }
      raise Error, (@reoffer ? "Only a lapsed offer can be sent again" : "None of the ticked requests can be accepted. Tick requests that are waiting for a decision") if list.empty?
      raise Error.new("The fare and start can be changed for one request at a time. Accept one request", field: @quote.key?(:amount) ? :amount : :start_on) if @quote && list.size > 1
      if (gone = list.find { it.household&.discarded? })
        raise Error, "#{gone.child_name}'s Family was deleted in the Convoy App. This request can't be accepted"
      end

      school = list.first.school
      @answers = BusAnswers.new(school)
      @book = Fare::Book.new(school)
      @settings = FinanceSetting.current
      ApplicationRecord.transaction do
        BusRequests.lock!(school, list)
        list.each { accept(it, Time.current) }
      end
      list
    end

    private

    def accept(req, now)
      free = @book.school_pays?(req.academic_year)
      base = Fare.base(req, book: @book)
      start = quote_start(req, base, free)
      req.log!("Start date moved from #{fmt(req.start_on)} to #{fmt(start)}", by: @user, at: now) if start && start != req.start_on
      req.start_on = start if start
      fare = @reoffer && req.offer ? req.offer.slice(:amount, :base, :unit, :note, :reason, :different_stops, :cca_amount).symbolize_keys : fare_of(req, base, free)
      hours = req.academic_year&.registration&.confirm_hours || 48
      req.offer!(**fare, from_on: req.start_on, offered_by: @user, offered_at: now, answer_by: free ? nil : now + hours.hours) if fare
      hold_seats(req)
      req.update!(status: free ? "Active" : "Accepted", reason: nil, family: SchoolBills::FirstDetails.family_of(req), **Telling.columns(@tell, day: req.start_on || now.to_date, now:))
      why = [ fare[:reason], fare[:note] ].compact_blank.join(". ") if fare
      at = " at S$#{format('%.2f', fare[:amount])} a #{fare[:unit]}#{" (#{why})" if why.present?}" if fare
      if free
        req.log!("Accepted#{at}. The school pays, so there is no first invoice. Service is active", by: @user, at: now)
      else
        bill = write_bill(req, now)
        req.log!("#{@reoffer ? 'Offer sent again' : 'Accepted'}#{at}. First invoice #{bill.number} sent. Parent has #{hours} hours to pay", by: @user, at: now)
      end
      Link.call(req, user: @user) unless req.renew || req.school_rider
      PlanSync.call(req, user: @user) if free
    end

    # A child who already rides (a renewal) stays on their bus. Each seat held counts for the next request.
    def hold_seats(req)
      return if @answers.stays_on(req)

      picks = Picks.new(@answers, req, date: req.start_on, picks: @reoffer ? Picks.of(req) : @pick, stop: @stop, strict: @quote.present? && !req.renew)
      picks.save!
      @no_bus[req] = picks.without_bus if picks.without_bus.any?
      @answers.routes.holds_changed!
    end

    def fare_of(req, base, free)
      amount = @quote ? @quote[:amount].to_d : base[:amount].to_d
      return if free && !amount.positive?
      raise Error, "#{req.child_name} has no fare from Bus Fares. Accept this request on its own and enter the fare" unless amount.positive?

      { amount:, base: base[:quote]&.amount, cca_amount: base[:cca_amount], unit: base[:unit], reason: @quote&.dig(:reason).presence, note: @quote&.dig(:note).presence, different_stops: base[:quote]&.rule }
    end

    # The start the admin picked (checked against what the family asked); the parent is told why when the fare differs (reason, or
    # the note) and when the start is later (note).
    def quote_start(req, base, free)
      return unless @quote

      amount = @quote[:amount].to_s.gsub(/[^\d.]/, "").to_d
      raise Error.new("Enter the monthly fare, more than 0", field: :amount) unless amount.positive? || free

      start = @quote[:start_on].presence && Date.parse(@quote[:start_on].to_s)
      raise Error.new("Pick the start date", field: :start_on) unless start

      err = BusRequests.start_error(req, start)
      raise Error.new(err, field: :start_on) if err

      note, reason = @quote.values_at(:note, :reason).map { it.to_s.strip.presence }
      diff = amount.positive? && amount != base[:amount].to_d
      late = BusRequests.start_late?(req, start)
      if (diff && !reason && !note) || (late && !note)
        why = diff && !reason && late ? "the fare differs and the start is later than asked" : late ? "the start is later than they asked" : "the fare differs from Bus Fares"
        raise Error.new("Add a note for the parent: #{why}", field: :note)
      end
      @quote = @quote.merge(amount:, note:, reason: (reason if diff))
      start
    rescue Date::Error
      raise Error.new("Pick the start date", field: :start_on)
    end

    def write_bill(req, now)
      settings = @settings
      bill = req.first_bill || req.build_first_bill(school: req.school, kind: "first", number: Finance::Numbering.next!("inv", settings:), created_by: @user,
                                                        issued_by: @user, issued_at: now)
      split = FinanceSetting.split(req.offer.amount, on: settings.gst_on?, rate: settings.gst_rate, mode: settings.gst_mode)
      period = Fare.first_period(req, book: @book)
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
