# Change of Address (3 steps): the new address, the move date and the children (every child who rides, and every child
# with an application in progress), then the sessions that move, then the fares before and after. The move date follows
# each school's Payment & Refund Policy (notice days, start any day / a Monday / the first school day of a month, how
# far ahead); with several schools the strictest applies, on a day every school has a bus. A higher fare is accepted here
# (accepted_fare per child), so the company can confirm it without asking again. One request (kind adr) per child; "Update the Family's residential address" keeps the address to apply once the company confirms (MoveHome).
module ConvoyApp
  module Parents
    class AddressChange < RiderRequest
      RANK = { "any" => 0, "mon" => 1, "first" => 2 }.freeze
      LOOK = 150

      # places: { pickup:, dropoff: } now (SchoolFares::Place).
      Kid = Data.define(:dependant, :school, :company, :rider, :family, :request, :service, :current_fare, :places)
      Rule = Data.define(:lead, :start, :max, :from, :to, :schools)

      # Children who can move: riders (their current fare as Family Bills charge it: agreed with the company, else Bus Fares) and children whose
      # application is in progress (its quote or estimate).
      def self.kids(household)
        riders = RiderRequest.kids(household).map do |k|
          Parents.within(k.company) do
            year = AcademicYear.default_for(k.school)
            places = SchoolFares::RiderPlaces.of(k.rider)
            fare = RiderRequest.agreed_fare(k.rider, places, k.school, year, Date.current) ||
                   Estimate.call(school: k.school, year:, point: places[:pickup], dropoff: places[:dropoff], am: k.rider.am, pm: k.rider.pm, cca: places[:cca], start_on: Date.current)[:amount] ||
                   BusRequest.where(school_rider_id: k.rider.id, kind: %w[new adr svc], status: "Active").order(:submitted_at).last&.offer&.amount
            Kid.new(dependant: k.dependant, school: k.school, company: k.company, rider: k.rider, family: k.family, request: nil, service: k.service,
                    current_fare: fare, places: places.slice(:pickup, :dropoff))
          end
        end
        taken = riders.map { it.dependant.id }.to_set
        facts = ConvoyApp::Households::BusService.facts(household)
        apps = household.dependants.reject { taken.include?(it.id) }.filter_map do |d|
          req = facts[d.id]&.dig(:request)
          next unless req && %w[Requested Under\ Review Accepted Waitlisted].include?(req.live_status)

          Parents.within(req.company) do
            r = BusRequest.includes(school: :company).find(req.id)
            Kid.new(dependant: d, school: r.school, company: r.company, rider: nil, family: r.family, request: r, service: Present.service(r),
                    current_fare: r.offer&.amount || r.estimate, places: SchoolFares.places_of(r).slice(:pickup, :dropoff))
          end
        end
        riders + apps
      end

      # The strictest rule of the schools and the dates allowed (call with today in the first school's time zone).
      def self.rule(kids, today)
        rules = kids.map(&:school).uniq.map do |school|
          Parents.within(school.company) do
            p = SchoolPolicyVersion.current_for(school.policy_versions, today)
            { lead: p&.address_notice_days || 14, start: p&.address_start || "any", max: p&.address_max_days || 90, school: }
          end
        end
        rules = [ { lead: 14, start: "any", max: 90, school: nil } ] if rules.empty?
        lead = rules.map { it[:lead] }.max
        max = rules.map { it[:max] }.min
        start = rules.map { it[:start] }.max_by { RANK[it] }
        Rule.new(lead:, start:, max:, from: today + lead, to: today + [ lead, max ].max, schools: rules.filter_map { it[:school] })
      end

      # Every date allowed by the rule: a weekday that is a bus day at every school (school day of its year, not a public
      # holiday of its company; a date outside any year counts), a Monday or the month's first such day when asked.
      def self.dates(rule)
        days = rule.schools.map do |s|
          Parents.within(s.company) do
            years = s.academic_years.includes(:terms, :holidays).to_a
            ph = PublicHoliday.between(rule.from.beginning_of_month, rule.to).pluck(:date).to_set
            (rule.from.beginning_of_month..rule.to).select do |d|
              y = years.find { it.starts_on <= d && d <= it.ends_on }
              !d.saturday? && !d.sunday? && !ph.include?(d) && (y.nil? || y.school_day?(d))
            end.to_set
          end
        end
        ok = days.reduce { |a, b| a & b } || (rule.from.beginning_of_month..rule.to).reject { it.saturday? || it.sunday? }.to_set
        (rule.from..rule.to).select do |d|
          next false unless ok.include?(d)
          next d.monday? if rule.start == "mon"
          next (d.beginning_of_month...d).none? { ok.include?(it) } if rule.start == "first"

          true
        end
      end

      def initialize(member:, params:, preview: false)
        super(member:, params:)
        @preview = preview
      end

      def call
        postal = @params[:postal].to_s.gsub(/\D/, "")
        raise Error.new("Enter the new 6-digit postal code, like 238823", field: :postal, code: "required") unless postal.match?(/\A\d{6}\z/)

        block = @params[:block].to_s.squish
        street = @params[:street].to_s.squish
        raise Error.new("Enter the block or house number and the street", field: :block, code: "required") if block.empty? || street.empty?

        kids = chosen
        today = Parents.within(kids.first.company) { Date.current }
        rule = self.class.rule(kids, today)
        move = Date.parse(@params[:move_on].to_s)
        raise Error.new("Pick the date from the calendar", field: :move_on, code: "not_in_list") unless self.class.dates(rule).include?(move)

        home = { block:, street:, floor: @params[:floor].to_s.squish.presence, unit: @params[:unit].to_s.squish.presence, postal: }
        address = Household.new(home).address
        hit = Geo.locate(postal)
        point = { postal:, lat: hit&.dig(:lat), lng: hit&.dig(:lng) }
        rows = kids.map { row(it, point, move) }
        return review(rows, address, postal, move) if @preview

        rows.each { accept_fare!(it) }
        now = Time.current
        snapshot = ActiveModel::Type::Boolean.new.cast(@params[:update_home]) ? home.merge(line2: nil, lat: point[:lat], lng: point[:lng]).stringify_keys : nil
        ApplicationRecord.transaction { rows.map { create(it, address, point, move, snapshot, now) } }
      rescue Date::Error
        raise Error.new("Pick the date from the calendar", field: :move_on, code: "not_in_list")
      end

      private

      # The children picked and the sessions that move ({ dependant_id, am, pm }); at least one session.
      def chosen
        list = Array(@params[:children]).map { it.to_h.symbolize_keys }
        raise Error.new("Choose at least one child", field: :children, code: "required") if list.empty?

        all = self.class.kids(@household)
        out = list.each_with_index.map do |c, index|
          kid = all.find { it.dependant.id == c[:dependant_id].to_i } or raise Error.new("Choose a child who rides or has a bus request", field: :children)
          am = kid.service != "pm" && c.fetch(:am, true).then { ActiveModel::Type::Boolean.new.cast(it) }
          pm = kid.service != "am" && c.fetch(:pm, true).then { ActiveModel::Type::Boolean.new.cast(it) }
          [ kid, am, pm, c[:accepted_fare], index ]
        end
        raise Error.new("Choose Morning or Afternoon for at least one child", field: :children, code: "required") if out.none? { _2 || _3 }

        out.select { _2 || _3 }.map { |kid, am, pm, accepted, index| { kid:, am:, pm:, accepted:, index: } }.tap { @sessions = it }.map { it[:kid] }
      end

      # A fare the school pays is not the parent's to accept.
      def must_accept?(r) = !r[:school_pays] && r[:new_fare].to_d > r[:kid].current_fare.to_d

      # A higher fare is accepted before the request is sent ("I accept the new fare"): the amount the review showed, so a fare the
      # company changed in between is looked at again.
      def accept_fare!(r)
        return unless must_accept?(r)

        amount = BigDecimal(r[:accepted].to_s, exception: false)
        field = "children[#{r[:index]}].accepted_fare"
        raise Error.new("Accept the new fare to send the request", field:, field_code: "must_accept") unless amount&.positive?
        return if amount.round(2) == r[:new_fare]

        raise Error.new("The new fare for #{r[:kid].dependant.first_name} is now #{Present.money(r[:new_fare])} a #{r[:unit]}. Check it and accept it again", code: "fare_changed", field:)
      end

      def row(kid, point, move)
        s = @sessions.find { it[:kid] == kid }
        # A 2-way rider with one session moving keeps the other session's place.
        stay = kid.places[s[:am] ? :dropoff : :pickup] if kid.service == "both" && s[:am] != s[:pm]
        cca = pays = false
        fare = Parents.within(kid.company) do
          cca = kid.request ? kid.request.cca : SchoolFares::RiderPlaces.of(kid.rider)[:cca]
          year = kid.request&.academic_year || AcademicYear.default_for(kid.school, move)
          pays = SchoolFares.school_pays?(kid.school, year)
          Estimate.call(school: kid.school, year:, point: s[:am] || stay.nil? ? point : stay, dropoff: s[:pm] || stay.nil? ? point : stay,
                        am: kid.service != "pm", pm: kid.service != "am", cca:, cca_from: kid.request&.cca_from, start_on: move)
        end
        { kid:, cca:, school_pays: pays, am: s[:am], pm: s[:pm], accepted: s[:accepted], index: s[:index], old: kid.places[s[:am] ? :pickup : :dropoff], new_fare: fare[:amount], unit: fare[:unit],
          rule_text: fare[:rule_text], rule: fare[:rule], cca_amount: fare[:cca_later] ? 0 : fare[:cca].to_d, stay: }
      end

      def review(rows, address, postal, move)
        { move_on: move, new_address: "#{address}, S#{postal}",
          children: rows.map do |r|
            k = r[:kid]
            { dependant_id: k.dependant.id, name: k.dependant.name, school: k.school.name, company: Parents.company_json(k.company),
              old_address: [ r[:old].address, "S#{r[:old].postal}" ].compact.join(", "),
              moves: [ ("Morning pick-up moves" if r[:am]), ("Afternoon drop-off moves" if r[:pm]) ].compact,
              current_fare: k.current_fare, new_fare: r[:new_fare], difference: r[:new_fare] && k.current_fare && (r[:new_fare] - k.current_fare).round(2), unit: r[:unit],
              school_pays: r[:school_pays], must_accept: must_accept?(r), rule_text: r[:rule_text] }
          end,
          must_accept: rows.any? { must_accept?(it) },
          note: "#{rows.map { it[:kid].company.name }.uniq.join(' and ')} confirms the new pick-up point and fare before #{Parents.long(move)}. " \
                "The current service runs unchanged until then." }
      end

      # The fare the parent saw and accepted on sending: they are asked again only above it, or for another date (BusRequests::AskParent).
      def keep_fare(req, r, move, now)
        amount = r[:new_fare]
        return if r[:school_pays] || !amount&.positive?

        req.fare_offers.create!(company: req.company, source: "app", amount:, base: amount, cca_amount: r[:cca_amount], unit: r[:unit], different_stops: r[:rule], from_on: move, offered_at: now,
                                accepted_amount: amount, accepted_at: now, accepted_by_app_account: @account)
      end

      def create(r, address, point, move, snapshot, now)
        k = r[:kid]
        Parents.within(k.company) do
          year = k.request&.academic_year || AcademicYear.default_for(k.school, move)
          req = k.school.bus_requests.create!(
            academic_year: year, kind: "adr", source: "app", status: "Requested", submitted_at: now, household: @household, dependant: k.dependant,
            app_account: @account, school_rider: k.rider, family: k.family, child_name: k.dependant.name, level: k.rider&.grade || k.request&.level,
            old_address: r[:old].address, old_postal: r[:old].postal, address:, postal: point[:postal], lat: point[:lat], lng: point[:lng],
            stay_address: r[:stay]&.address, stay_postal: r[:stay]&.postal, stay_lat: r[:stay]&.lat, stay_lng: r[:stay]&.lng,
            am: r[:am], pm: r[:pm], cca: r[:cca], effective_on: move, current_fare: k.current_fare, estimate: r[:new_fare], new_home: snapshot, **Parents.parent(@account)
          )
          log(req, "Change of address", now)
          keep_fare(req, r, move, now)
          req
        end
      end
    end
  end
end
