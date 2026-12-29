# Set Up School Bus: the starting answers (prototype sbwDef, what suits most primary schools, so Next all the way gives
# a working school), the MOE calendars to pick from, the sign-up dates rule and the lists the screens offer.
module SchoolSetup
  module Defaults
    DUE = {
      "b14" => { label: "14 days before the month", due_rule: "before", due_days_before: 14, due_day: 1 },
      "b7" => { label: "7 days before the month", due_rule: "before", due_days_before: 7, due_day: 1 },
      "d1" => { label: "The 1st of the month", due_rule: "day", due_days_before: 14, due_day: 1 },
      "d7" => { label: "The 7th of the month", due_rule: "day", due_days_before: 14, due_day: 7 },
      "d14" => { label: "The 14th of the month", due_rule: "day", due_days_before: 14, due_day: 14 }
    }.freeze
    BILL_DAYS = [ 7, 14, 21 ].freeze
    FREE_SEATS = [ 0, 5, 10, 15, 20 ].freeze
    WEEKDAYS = [ 1, 2, 3, 4, 5 ].freeze

    module_function

    def call(today: Date.current, first_day: nil, school: nil)
      {
        answers: start(today:, first_day:),
        moe_calendars: Moe.all(today),
        bills_sent: bills_sent(school),
        options: {
          sections: SchoolLevel::SECTIONS.map { |k, (name, group, text, levels)| { key: k, name:, group:, description: text, levels: } },
          due: DUE.map { |k, v| { value: k, label: v[:label] } }, bill_days_before: BILL_DAYS, free_seats_pct: FREE_SEATS,
          payers: [ { value: "distance", label: "Parents, by Distance" }, { value: "one_price", label: "Parents, One Price" }, { value: "school", label: "The School" } ],
          different_stops: [ { value: "higher", label: "The higher two-way price" }, { value: "half_each", label: "Half of each two-way price, added up" },
                             { value: "two_one_way", label: "Two one-way prices, added up" } ],
          session_kinds: [ { value: "school", label: "To School" }, { value: "home", label: "To Home" }, { value: "cca", label: "To Home, after CCA" } ]
        }
      }
    end

    # The answers a new setup starts from (also kept on the wizard when it is made, so Next all the way works).
    def start(today: Date.current, first_day: nil)
      year = today.year + (today.month >= 9 ? 1 : 0)
      moe = Moe.calendar(year) || { year:, label: "Term", terms: Array.new(4) { { starts_on: nil, ends_on: nil } }, holidays: [] }
      first = first_day || moe[:terms].first[:starts_on] || Date.new(year, 1, 4)
      answers(year, moe).merge(dates(first, today))
    end

    def answers(year, moe)
      {
        name: "", address: "", postal: "", sections: [ "pri" ], bus_bay: "", contact_name: "", contact_email: "",
        calendar: "moe", year:, label: moe[:label], terms: moe[:terms], holidays: moe[:holidays], days: WEEKDAYS,
        sessions: [ { kind: "school", name: "Morning", arrive_from: "07:00", arrive_to: "07:20", days: WEEKDAYS },
                    { kind: "home", name: "Afternoon", leave: "13:45", days: WEEKDAYS } ],
        max_ride_minutes: 45, free_seats_pct: 10, attendants: "statutory", attendants_by: "us", door_to_door: true,
        handover_adult: true, handover_levels: %w[P1 P2],
        payer: "distance",
        tiers: [ [ 2, 150, 95 ], [ 4, 180, 115 ], [ 6, 210, 135 ], [ nil, 240, 155 ] ].map { |km, two, one| { max_km: km, fare: two, one_way_fare: one } },
        one_price: { fare: 180, one_way_fare: 115 }, different_stops: "higher",
        due: "b14", bill_days_before: 7, notice_months: 1, renew: true, show_fare: true
      }
    end

    # Sign-up opens in a week and closes three weeks before the first day; when that leaves under a week, it stays open
    # for two weeks and the service starts on the Monday a week after it closes (never before the first day).
    def dates(first_day, today = Date.current)
      opens = today + 7
      closes = first_day - 21
      return { opens_on: opens, closes_on: closes, service_starts_on: first_day } if closes >= opens + 7

      closes = opens + 14
      start = closes + 7
      start += 1 until start.monday?
      { opens_on: opens, closes_on: closes, service_starts_on: [ start, first_day ].max }
    end

    # Bills Sent is one company setting: set in the setup only for the first school, shown read-only after that.
    def bills_sent(school)
      s = FinanceSetting.current
      { draft_days: s.school_bill_draft_days, start_rule: s.school_bill_start_rule, editable: bills_editable?(school) }
    end

    def bills_editable?(school) = School.where.not(id: school&.id).none?
  end
end
