# Set Up School Bus: the answers as sent (any step's fields), cleaned into the JSON kept on the wizard (string keys,
# whole numbers for days, booleans cast), and the check of each step (prototype sbwCheck): the first thing missing, in
# words, or nil.
module SchoolSetup
  module Answers
    PERMIT = [
      :name, :address, :postal, :bus_bay, :contact_name, :contact_email, { sections: [] },
      :calendar, :year, :label, { days: [] }, { terms: %i[starts_on ends_on] }, { holidays: %i[name starts_on ends_on public_holiday_id] },
      { sessions: [ :kind, :name, :arrive_from, :arrive_to, :leave, { days: [] } ] },
      :max_ride_minutes, :free_seats_pct, :attendants, :attendants_by, :door_to_door, :handover_adult, { handover_levels: [] },
      :payer, { tiers: %i[max_km fare one_way_fare] }, { one_price: %i[fare one_way_fare] },
      :opens_on, :closes_on, :service_starts_on, :due, :bill_days_before, :notice_months, :renew, :show_fare
    ].freeze
    BOOLS = %w[door_to_door handover_adult renew show_fare].freeze
    LABELS = %w[Term Semester].freeze
    KINDS = %w[school home cca].freeze
    PAYERS = %w[distance one_price school].freeze
    EMAIL = /\A\S+@\S+\.\S+\z/
    HM = /\A([01]\d|2[0-3]):[0-5]\d\z/

    module_function

    def clean(params)
      h = params.to_h.deep_stringify_keys
      BOOLS.each { h[it] = ActiveModel::Type::Boolean.new.cast(h[it]) || false if h.key?(it) }
      h["days"] = days(h["days"]) if h.key?("days")
      h["sections"] = Array(h["sections"]).map(&:to_s) & SchoolLevel::SECTIONS.keys if h.key?("sections")
      h["sessions"] = Array(h["sessions"]).map { it.merge("days" => days(it["days"])) } if h.key?("sessions")
      h["handover_levels"] = Array(h["handover_levels"]).map(&:to_s).compact_blank if h.key?("handover_levels")
      h
    end

    def days(list) = Array(list).map(&:to_i).select { it.between?(1, 7) }.uniq.sort

    def problem(n, a, today: Date.current)
      case n
      when 1 then school(a)
      when 2 then calendar(a)
      when 3 then times(a)
      when 4 then requirements(a)
      when 5 then fares(a)
      when 6 then sign_up(a, today)
      end
    end

    def school(a)
      return "Enter the school name" if a["name"].to_s.strip.empty?
      return "The postal code has 6 digits" if a["postal"].present? && !a["postal"].to_s.gsub(/\s/, "").match?(/\A\d{6}\z/)
      return "Pick the levels this school teaches" if Array(a["sections"]).empty?

      "Check the school email" if a["contact_email"].present? && !a["contact_email"].to_s.strip.match?(EMAIL)
    end

    def calendar(a)
      label = LABELS.include?(a["label"]) ? a["label"] : "Term"
      terms = Array(a["terms"])
      return "Add the #{label.downcase}s" if terms.empty?
      return "A semester calendar has 2 semesters" if label == "Semester" && terms.size != 2
      return "A term calendar has 3 or 4 terms" if label == "Term" && !terms.size.between?(3, 4)

      prev = nil
      terms.each.with_index(1) do |t, i|
        from = date(t["starts_on"])
        to = date(t["ends_on"])
        return "#{label} #{i}: pick the first and last day" unless from && to
        return "#{label} #{i}: the last day is before the first day" if to < from
        return "#{label} #{i} starts before #{label.downcase} #{i - 1} ends" if prev && from <= prev

        prev = to
      end
      return "The terms cover more than one year" if prev - date(terms.first["starts_on"]) > 365
      return "Pick the days the school is open" if Array(a["days"]).empty?

      Array(a["holidays"]).each.with_index(1) do |h, i|
        return "Holiday #{i} needs a name" if h["name"].to_s.strip.empty?
        return "#{h['name']}: check the dates" unless date(h["starts_on"]) && (h["ends_on"].blank? || date(h["ends_on"]))
      end
      nil
    end

    def times(a)
      list = Array(a["sessions"])
      return "Add at least one time" if list.empty?

      names = list.map { it["name"].to_s.strip.downcase }
      list.each do |s|
        name = s["name"].to_s.strip
        return "Every time needs a name" if name.empty?
        return "Two times are called #{name}" if names.count(name.downcase) > 1
        return "#{name}: pick the days" if Array(s["days"]).empty?
        return "#{name}: pick To School, To Home or To Home, after CCA" unless KINDS.include?(s["kind"])

        if s["kind"] == "school"
          return "#{name}: enter the time" unless s["arrive_from"].to_s.match?(HM) && s["arrive_to"].to_s.match?(HM)
          return "#{name}: the second time must be later" if s["arrive_to"] <= s["arrive_from"]
        elsif !s["leave"].to_s.match?(HM)
          return "#{name}: enter the time"
        end
      end
      nil
    end

    def requirements(a)
      return "The longest ride is between 10 and 180 minutes" unless whole(a["max_ride_minutes"])&.between?(10, 180)
      return "Seats kept free is between 0 and 50 %" unless whole(a["free_seats_pct"].presence || 0)&.between?(0, 50)
      return "Pick when a bus needs an attendant" unless %w[statutory all].include?(a["attendants"])

      "Pick who provides the attendants" unless %w[us operator].include?(a["attendants_by"])
    end

    def fares(a)
      return "Pick who pays" unless PAYERS.include?(a["payer"])

      rows = a["payer"] == "distance" ? Array(a["tiers"]) : [ a["one_price"] || {} ]
      return "Add at least one line" if rows.empty?

      rows.each_with_index do |t, i|
        return "Enter both prices on every line" unless money(t["fare"])&.positive? && money(t["one_way_fare"])
        next unless a["payer"] == "distance" && i < rows.size - 1

        before = i.zero? ? 0 : money(rows[i - 1]["max_km"]).to_d
        return "Each distance must be further than the one before" unless money(t["max_km"]).to_d > before
      end
      "Enter the email the school bill goes to" if a["payer"] == "school" && !a["contact_email"].to_s.strip.match?(EMAIL)
    end

    def sign_up(a, today)
      opens = date(a["opens_on"])
      closes = date(a["closes_on"])
      start = date(a["service_starts_on"])
      return "Pick the three dates" unless opens && closes && start
      return "Sign-up opens tomorrow at the earliest" if opens <= today
      return "Sign-up must close after it opens" if closes <= opens
      return "The service must start after sign-up opens" if start <= opens
      return "Enter the notice to stop" unless whole(a["notice_months"])&.between?(0, 12)
      return "Pick when payment is due" unless Defaults::DUE.key?(a["due"])

      "Pick when bills are sent" unless Defaults::BILL_DAYS.include?(whole(a["bill_days_before"]))
    end

    def date(v)
      v.present? ? Date.iso8601(v.to_s) : nil
    rescue Date::Error
      nil
    end

    def whole(v) = v.to_s.match?(/\A\d+\z/) ? v.to_i : nil
    def money(v) = v.to_s.match?(/\A\d+(\.\d+)?\z/) ? v.to_d : nil
  end
end
