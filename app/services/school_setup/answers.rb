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
      :payer, :different_stops, { tiers: %i[max_km fare one_way_fare] }, { one_price: %i[fare one_way_fare] },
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
      return bad("name", "Enter the school name") if a["name"].to_s.strip.empty?
      return bad("postal", "The postal code has 6 digits. Correct it") if a["postal"].present? && !a["postal"].to_s.gsub(/\s/, "").match?(/\A\d{6}\z/)
      return bad("sections", "Pick the levels this school teaches") if Array(a["sections"]).empty?

      bad("contact_email", "Check the school email, it should look like name@school.edu.sg") if a["contact_email"].present? && !a["contact_email"].to_s.strip.match?(EMAIL)
    end

    def calendar(a)
      label = LABELS.include?(a["label"]) ? a["label"] : "Term"
      terms = Array(a["terms"])
      return bad("terms", "Add the #{label.downcase}s with their first and last days") if terms.empty?
      return bad("terms", "A semester calendar has 2 semesters, not #{terms.size}") if label == "Semester" && terms.size != 2
      return bad("terms", "A term calendar has 3 or 4 terms, not #{terms.size}") if label == "Term" && !terms.size.between?(3, 4)

      prev = nil
      terms.each.with_index(1) do |t, i|
        from = date(t["starts_on"])
        to = date(t["ends_on"])
        return bad("terms[#{i - 1}].#{from ? 'ends_on' : 'starts_on'}", "#{label} #{i}: pick the first and last day") unless from && to
        return bad("terms[#{i - 1}].ends_on", "#{label} #{i}: the last day is before the first day. Change one of them") if to < from
        return bad("terms[#{i - 1}].starts_on", "#{label} #{i} starts before #{label.downcase} #{i - 1} ends. Pick a later first day") if prev && from <= prev

        prev = to
      end
      return bad("terms", "The terms cover more than one year. Keep them within 12 months") if prev - date(terms.first["starts_on"]) > 365
      return bad("days", "Pick the days the school is open") if Array(a["days"]).empty?

      Array(a["holidays"]).each.with_index(1) do |h, i|
        return bad("holidays[#{i - 1}].name", "Holiday #{i} needs a name") if h["name"].to_s.strip.empty?
        return bad("holidays[#{i - 1}].starts_on", "#{h['name']}: check the dates of this holiday") unless date(h["starts_on"]) && (h["ends_on"].blank? || date(h["ends_on"]))
      end
      nil
    end

    def times(a)
      list = Array(a["sessions"])
      return bad("sessions", "Add at least one school time") if list.empty?

      names = list.map { it["name"].to_s.strip.downcase }
      list.each_with_index do |s, j|
        name = s["name"].to_s.strip
        return bad("sessions[#{j}].name", "Every time needs a name. Name time #{j + 1}") if name.empty?
        return bad("sessions[#{j}].name", "Two times are called #{name}. Give each its own name") if names.count(name.downcase) > 1
        return bad("sessions[#{j}].days", "#{name}: pick the days") if Array(s["days"]).empty?
        return bad("sessions[#{j}].kind", "#{name}: pick To School, To Home or To Home, after CCA") unless KINDS.include?(s["kind"])

        if s["kind"] == "school"
          return bad("sessions[#{j}].#{s['arrive_from'].to_s.match?(HM) ? 'arrive_to' : 'arrive_from'}", "#{name}: enter the time the buses arrive") unless s["arrive_from"].to_s.match?(HM) && s["arrive_to"].to_s.match?(HM)
          return bad("sessions[#{j}].arrive_to", "#{name}: the second time #{s['arrive_to']} is not after #{s['arrive_from']}. Pick a later time") if s["arrive_to"] <= s["arrive_from"]
        elsif !s["leave"].to_s.match?(HM)
          return bad("sessions[#{j}].leave", "#{name}: enter the time the buses leave")
        end
      end
      nil
    end

    def requirements(a)
      return bad("max_ride_minutes", "The longest ride is between 10 and 180 minutes") unless whole(a["max_ride_minutes"])&.between?(10, 180)
      return bad("free_seats_pct", "Seats kept free is between 0 and 50 %") unless whole(a["free_seats_pct"].presence || 0)&.between?(0, 50)
      return bad("attendants", "Pick when a bus needs an attendant") unless %w[statutory all].include?(a["attendants"])

      bad("attendants_by", "Pick who provides the attendants") unless %w[us operator].include?(a["attendants_by"])
    end

    def fares(a)
      return bad("payer", "Pick who pays") unless PAYERS.include?(a["payer"])

      rows = a["payer"] == "distance" ? Array(a["tiers"]) : [ a["one_price"] || {} ]
      return bad("tiers", "Add at least one fare line") if rows.empty?

      rows.each_with_index do |t, i|
        return bad("#{a['payer'] == 'distance' ? "tiers[#{i}]" : 'one_price'}.#{money(t['fare'])&.positive? ? 'one_way_fare' : 'fare'}", "Enter both prices on every line") unless money(t["fare"])&.positive? && money(t["one_way_fare"])
        next unless a["payer"] == "distance" && i < rows.size - 1

        before = i.zero? ? 0 : money(rows[i - 1]["max_km"]).to_d
        return bad("tiers[#{i}].max_km", "Each distance must be further than the one before. Enter more than #{before.to_s('F').delete_suffix('.0')} km on line #{i + 1}") unless money(t["max_km"]).to_d > before
      end
      unless [ nil, "", *FareTable::DIFFERENT_STOPS ].include?(a["different_stops"])
        return bad("different_stops", "Pick how different morning and afternoon stops are charged")
      end

      bad("contact_email", "Enter the email the school bill goes to") if a["payer"] == "school" && !a["contact_email"].to_s.strip.match?(EMAIL)
    end

    def sign_up(a, today)
      opens = date(a["opens_on"])
      closes = date(a["closes_on"])
      start = date(a["service_starts_on"])
      return bad(%w[opens_on closes_on service_starts_on].find { !date(a[it]) }, "Pick the three dates: sign-up opens, sign-up closes and service starts") unless opens && closes && start
      return bad("opens_on", "Sign-up opens tomorrow at the earliest. Pick a later date") if opens <= today
      return bad("closes_on", "Sign-up must close after it opens. Pick a later date") if closes <= opens
      return bad("service_starts_on", "The service must start after sign-up opens. Pick a later date") if start <= opens
      return bad("notice_months", "Enter the notice to stop, 0 to 12 months") unless whole(a["notice_months"])&.between?(0, 12)
      return bad("due", "Pick when payment is due") unless Defaults::DUE.key?(a["due"])

      bad("bill_days_before", "Pick when bills are sent") unless Defaults::BILL_DAYS.include?(whole(a["bill_days_before"]))
    end

    # [message, param path under answers] of a failed check.
    def bad(field, message) = [ message, field ]

    def date(v)
      v.present? ? Date.iso8601(v.to_s) : nil
    rescue Date::Error
      nil
    end

    def whole(v) = v.to_s.match?(/\A\d+\z/) ? v.to_i : nil
    def money(v) = v.to_s.match?(/\A\d+(\.\d+)?\z/) ? v.to_d : nil
  end
end
