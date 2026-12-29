# Set Up School Bus: writes one confirmed step into the Year Setup tables through their own Save services (the same
# checks and locks as Save & Lock on the Year Setup pages; prototype sbwPatch). Steps 3, 5 and 6 need the calendar
# locked first: write returns false and the step waits. A step the wizard already wrote may be written again: its lock
# is lifted first. A lock set anywhere else stays and the Save service refuses ("… is locked. Unlock to edit").
module SchoolSetup
  class WizardWriter
    attr_reader :year_changed

    def initialize(wizard, answers, user:, rewrite:, today: Date.current)
      @w = wizard
      @school = wizard.school
      @a = answers
      @user = user
      @rewrite = rewrite
      @today = today
      @year_changed = false
    end

    # true = written, false = waits for the calendar.
    def write(n)
      return false if SchoolSetupWizard::NEEDS_CALENDAR.include?(n) && !calendar_ready?

      send(:"step#{n}")
      true
    end

    def calendar_ready? = year.present? && SchoolSetup.locked?(school: @school, year:, section: :calendar) && year.terms.any?

    private

    def year = @w.academic_year

    def reopen!(step, section, year: nil)
      SchoolSetup.unlock!(school: @school, section:, year:) if @rewrite.include?(step) && SchoolSetup.locked?(school: @school, section:, year:)
    end

    # 1 School: the levels of the picked sections (the last one is the final level) and the bus bay's name.
    def step1
      levels = SchoolLevel::SECTIONS.select { |k, _| @a["sections"].include?(k) }.flat_map { |k, (*, names)| names.map { { name: it, section: k } } }
      levels.last[:final] = true
      reopen!(1, :levels)
      SchoolLevels::Save.call(@school, levels, user: @user)
      bay = @a["bus_bay"].to_s.strip
      Schools::BusBay.new(school: @school, actor: @user).save(name: bay) if bay.present?
      @school.levels.reset
    end

    # 2 Calendar: the academic year that holds the first term (made when missing), its terms and days (locked), and its
    # holidays (the year's special days are kept). A year made earlier by the setup for other dates is removed.
    def step2
      first = Date.iso8601(@a["terms"].first["starts_on"].to_s)
      key = AcademicYear.key_for(first.year, first.month)
      old = year
      if old && old.key != key
        AcademicYears::Destroy.call(old)
        @w.academic_year = nil
      end
      target = @school.academic_years.find_by(key:) || AcademicYears::Create.call(school: @school, start_year: first.year, start_month: first.month)
      @year_changed = old&.id != target.id
      @w.academic_year = target
      reopen!(2, :calendar, year: target)
      structure = @a["label"] == "Semester" ? "semester" : "term"
      AcademicYears::SaveCalendar.call(target, { structure:, period_count: @a["terms"].size, operating_days: @a["days"], cca_same_as_terms: true,
                                                 terms: @a["terms"].map { { starts_on: it["starts_on"], ends_on: it["ends_on"] } } }, user: @user)
      special = target.special_days.map { it.slice(:date, :kind, :description).symbolize_keys.merge(time: it.time_hm) }
      AcademicYears::SaveHolidays.call(target, holidays: Array(@a["holidays"]).map { it.slice("name", "starts_on", "ends_on", "public_holiday_id").symbolize_keys },
                                               special_days: special)
      @w.academic_year = target.reload
    end

    # 3 School Times: one bus session per line, on the school's open days; the way home has the buses at the school 30
    # to 10 minutes before they leave (dismissal 15 minutes before). Ride time and door to door come from step 4.
    def step3
      ride = Answers.whole(@a["max_ride_minutes"]) || 45
      d2d = @a.fetch("door_to_door", true)
      list = Array(@a["sessions"]).filter_map do |s|
        days = Array(s["days"]) & year.operating_days
        next if days.empty?

        cca = s["kind"] == "cca"
        row = { name: s["name"].to_s.strip, direction: s["kind"] == "school" ? "to_school" : "to_home", cca:,
                service: cca || !d2d ? "p2p" : "d2d", max_journey_minutes: ride, days: }
        row.merge(s["kind"] == "school" ? { arrive_from: s["arrive_from"], arrive_to: s["arrive_to"] } : home(s["leave"]))
      end
      raise ApplicationService::Error, "School Times: add a time on a day the school is open, or tick more open days" if list.empty?

      reopen!(3, :sessions, year:)
      BusSessions::Save.call(year, list, user: @user)
    end

    def home(leave)
      at = Clock.minutes(leave)
      { arrive_from: hm(at - 30), arrive_to: hm(at - 10), dismissal: hm(at - 15), depart: hm(at) }
    end

    def hm(minutes) = Clock.hm(minutes.clamp(0, 1439))

    # 4 Bus Requirements: the route rules, Attendant Rules (locked) with Hand Over to an Adult, and the bus sessions
    # again when they are written (ride time, door to door).
    def step4
      rule = @school.route_rule || @school.build_route_rule
      rule.update!(max_ride_minutes: @a["max_ride_minutes"].to_i, free_seats_pct: @a["free_seats_pct"].to_i, updated_by: @user)
      reopen!(4, :attendants)
      SchoolSetup.ensure_unlocked!(school: @school, section: :attendants)
      policy = @school.attendant_policy || @school.build_attendant_policy
      levels = @a["handover_adult"] ? @school.levels.map(&:name) & Array(@a["handover_levels"]) : []
      policy.update!(needs: @a["attendants"], sizes: [], provided_by: @a["attendants_by"], handover_adult: levels.any?, handover_levels: levels)
      SchoolSetup.lock!(school: @school, section: :attendants, user: @user)
      step3 if @w.saved?(3) && calendar_ready?
    end

    # 5 Fares: parents by distance (tiers), parents at one price, or one bill to the school per student; a month price
    # for 2-way and 1-way, billed every month that has school days.
    def step5
      rows = @a["payer"] == "distance" ? Array(@a["tiers"]) : [ @a["one_price"] || {} ]
      tiers = rows.each_with_index.map do |t, i|
        { max_km: i < rows.size - 1 ? t["max_km"].to_s : nil, fare: t["fare"].to_s, one_way_fare: t["one_way_fare"].to_s }
      end
      school = @a["payer"] == "school"
      months = FareTables.periods(year, nil, cycle: "month", months: (1..12).to_a).select { it[:school_days].positive? }.map { it[:starts_on].month }
      reopen!(5, :fares, year:)
      FareTables::Save.call(year, { payer: school ? "school" : "parents", basis: "distance", trip: "both", cycle: "month", months:, distribution: "bill",
                                    one_way: { type: "custom", value: nil }, different_stops: @a["different_stops"], tiers:,
                                    bill_to: { name: school ? @school.name : nil, contact: @a["contact_name"].to_s.strip.presence,
                                               email: school ? @a["contact_email"].to_s.strip : nil } }, user: @user)
    end

    # 6 Sign-up and Payment: Payment & Refund Policy version 1 from today (due date and notice; the rest Convoy
    # defaults), the registration as a draft (nothing is sent) and Bills Sent for the company's first school.
    def step6
      policy!
      registration!
      return unless Defaults.bills_editable?(@school)

      FinanceSetting.current.update!(school_bill_draft_days: @a["bill_days_before"].to_i, school_bill_start_rule: "prorate")
    end

    def policy!
      versions = @school.policy_versions
      versions.where(effective_on: @today..).destroy_all if versions.where(effective_on: ...@today).none?
      due = Defaults::DUE.fetch(@a["due"]).except(:label)
      Policies::Publish.call(@school.reload, Policies.default.merge(due, withdrawal_notice: @a["notice_months"].to_i, withdrawal_unit: "months",
                                                                    effective_on: @today.iso8601), user: @user)
    end

    def registration!
      raise ApplicationService::Error, "Bus Service Registration of AY #{year.key} is scheduled. Change it there" if year.registration&.scheduled?

      opens = Date.iso8601(@a["opens_on"].to_s)
      early = [ opens - (@a["renew"] ? 14 : 2), @today ].max
      SchoolRegistrations::Save.call(year, { renew_from: early, renew_to: opens - 1, general_from: opens, general_to: Date.iso8601(@a["closes_on"].to_s),
                                             service_starts_on: Date.iso8601(@a["service_starts_on"].to_s), auto_renew: !!@a["renew"],
                                             show_fare: !!@a["show_fare"] }, user: @user, status: "draft")
    end
  end
end
