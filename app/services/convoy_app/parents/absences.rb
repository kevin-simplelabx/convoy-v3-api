# Convoy App › Bus Not Required (port of the HTML's abs page, submitAbs and logic/absences.js): days a riding child does
# not need the school bus, for Both / Pick-up / Drop-off, Sick / Away / Other + a note. Rules (D1; R21, Q17 decided
# 2026-11-30): only School Bus days (no weekends, public holidays, school holidays, days off, days the child is not on
# the list), from tomorrow up to 120 days ahead (the run horizon); a day closes at 20:00 the day before, company time, for
# adding and removing ("For today, call the bus attendant"); a new entry replaces the one on the same date. One exception
# (Q17 = a, 2026-11-30): when the child asked with Ask My Parent, today's afternoon (Drop-off) may be added until the bus
# leaves school (Child::AskParent.answerable; a morning entry already there becomes Both); the driver is told at once
# (bell + push + runs_changed). Removing today stays closed. Saved in
# school_rider_absences, which the Scheduler passengers, School Live Ops, the Client Portal, the Driver app and the
# Convoy App already read. The adult who saved gets an inbox line already read (as the HTML); nothing is pushed.
#   Absences.new(member).show(dependant_id:, month:) / .save(...) / .remove(id)
module ConvoyApp
  module Parents
    class Absences
      Error = ApplicationService::Error

      AHEAD = Occurrences::Sync::HORIZON_DAYS
      CUTOFF_HOUR = 20
      CUTOFF_TEXT = "Changes close at 20:00 the day before. For today, call the bus attendant.".freeze
      MAX_DAYS = 31
      MAX_NOTE = 200

      def self.closes_at(date) = (date - 1).in_time_zone.change(hour: CUTOFF_HOUR)
      def self.open?(date, now = Time.current) = now < closes_at(date)
      def self.label(date) = date.strftime("%a %-d %b")
      def self.join(dates) = dates.map { label(it) }.then { it.size < 2 ? it.join : "#{it[0..-2].join(', ')} and #{it.last}" }

      def initialize(member)
        @member = member
        @household = member.household
        @account = member.app_account
      end

      def kids = @kids ||= RiderRequest.kids(@household)

      # GET: the child's month (every date with its state), the upcoming entries and the options.
      def show(dependant_id: nil, month: nil)
        return { kids: [], child: nil } if kids.empty?

        kid = dependant_id.present? ? kid!(dependant_id) : kids.first
        Parents.within(kid.company) { page(kid, month) }
      end

      # POST: Bus Not Required on the dates picked; replaces any entry on those dates.
      def save(dependant_id:, dates:, trip:, reason:, note: nil)
        kid = kid!(dependant_id)
        Parents.within(kid.company) do
          days = parse(dates)
          trip = trip.to_s
          reason = reason.to_s
          note = note.to_s.strip
          check_entry!(kid, trip, reason, note)
          cal = SchoolDays.new(kid.school, days.first, days.last)
          days.each { check_day!(kid, cal, it, trip) }
          SchoolRiderAbsence.transaction do
            days.each do |d|
              row = SchoolRiderAbsence.find_or_initialize_by(school: kid.school, rid: kid.rider.rid, date: d)
              row_trip = d == Date.current && row.persisted? && row.trip == "am" ? "both" : trip # keep this morning's entry
              row.update!(trip: row_trip, reason:, note: note.presence, reported_by: @account.display_name, app_account: @account)
            end
            recorded!(kid, days, reason)
            crew_told!(kid, @answer_leg) if @answer_leg
          end
          page(kid, days.first.strftime("%Y-%m")).merge(message: "Saved. Driver and bus attendant notified")
        rescue ActiveRecord::RecordNotUnique
          raise Error.new("This day was changed just now. Try again", code: "changed")
        end
      end

      # DELETE: one entry of a Family child, before its cut-off.
      def remove(id)
        kids.group_by(&:company).each do |company, list|
          done = Parents.within(company) do
            row = list.map { SchoolRiderAbsence.where(school_id: it.school.id, rid: it.rider.rid) }.reduce(:or).find_by(id:)
            next unless row

            kid = list.find { it.school.id == row.school_id && it.rider.rid == row.rid }
            closed!(row.date)
            row.destroy!
            page(kid, row.date.strftime("%Y-%m")).merge(message: "Removed. Bus resumes #{self.class.label(row.date)}")
          end
          return done if done
        end
        raise ActiveRecord::RecordNotFound
      end

      private

      def kid!(dependant_id) = kids.find { it.dependant.id == dependant_id.to_i } || raise(ActiveRecord::RecordNotFound)

      def sessions(kid) = %w[am pm].select { kid.rider.public_send(it) }

      def on_list?(kid, date) = (kid.rider.starts_on.nil? || kid.rider.starts_on <= date) && (kid.rider.ends_on.nil? || date <= kid.rider.ends_on)

      def page(kid, month)
        today = Date.current
        now = Time.current
        first = today.beginning_of_month
        last = (today + AHEAD).beginning_of_month
        m = (month_of(month) || first).clamp(first, last)
        range = m..m.end_of_month
        cal = SchoolDays.new(kid.school, range.first, range.last)
        mine = SchoolRiderAbsence.where(school: kid.school, rid: kid.rider.rid)
        month_rows = mine.where(date: range).index_by(&:date)
        answer = range.cover?(today) ? ConvoyApp::Child::AskParent.answerable(kid.dependant, kid.school, now:) : nil
        { kids: kids.map { { dependant_id: it.dependant.id, name: it.dependant.name, first_name: it.dependant.first_name, school: it.school.name } },
          child: { dependant_id: kid.dependant.id, name: kid.dependant.name, first_name: kid.dependant.first_name, sessions: sessions(kid) },
          company: Parents.company_json(kid.company),
          month: m.strftime("%Y-%m"), months: { first: first.strftime("%Y-%m"), last: last.strftime("%Y-%m") },
          days: range.map { cell(kid, cal, it, month_rows[it], today, now, answer) },
          cutoff: { time: "20:00", text: CUTOFF_TEXT },
          today_open: answer && { date: today, trips: [ "pm" ], until: answer.hm(answer.planned_leave),
                                  text: "#{kid.dependant.first_name} asked to skip this afternoon's bus. You can set Bus Not Required for this " \
                                        "afternoon until #{answer.hm(answer.planned_leave)}, when the bus leaves school." },
          upcoming: mine.where(date: today..).order(:date).map { entry(it, today, now) },
          options: { trips: [ %w[both Both], %w[am Pick-up], %w[pm Drop-off] ].map { |v, l| { value: v, label: l } },
                     reasons: SchoolRiderAbsence::APP_REASONS.map { |v, l| { value: v, label: l } } } }
      end

      # past / today / no_service / not_required / closed (after 20:00 the day before) / beyond (past the horizon) / open;
      # today_open = today's afternoon can still be set because the child asked (Ask My Parent; Drop-off only).
      def cell(kid, cal, date, row, today, now, answer = nil)
        state = if row && !(date == today && answer && row.trip == "am") then "not_required"
        elsif date < today then "past"
        elsif date == today then answer ? "today_open" : "today"
        elsif !cal.bus_day?(date) || !on_list?(kid, date) then "no_service"
        elsif date > today + AHEAD then "beyond"
        elsif !self.class.open?(date, now) then "closed"
        else "open"
        end
        { date:, state:, today: date == today, absence_id: row&.id, trip: row&.trip }
      end

      def entry(row, today, now)
        locked = !self.class.open?(row.date, now)
        { id: row.id, date: row.date, label: row.date == today ? "Today" : self.class.label(row.date), trip: row.trip,
          trip_label: SchoolRiderAbsence::APP_TRIPS[row.trip], reason: row.reason, note: row.note, meta: row.app_reason_text,
          locked:, can_remove: !locked, closes_at: self.class.closes_at(row.date), reported_by: row.reported_by }
      end

      def month_of(text)
        Date.strptime(text.to_s, "%Y-%m")
      rescue Date::Error
        nil
      end

      def parse(dates)
        list = Array(dates).map { Date.iso8601(it.to_s) }.uniq.sort
        raise Error.new("Pick at least one day", field: :dates, code: "required") if list.empty?
        raise Error.new("Pick up to #{MAX_DAYS} days at a time", field: :dates) if list.size > MAX_DAYS

        list
      rescue Date::Error
        raise Error.new("Send the dates as YYYY-MM-DD, like 2026-12-28", field: :dates)
      end

      def check_entry!(kid, trip, reason, note)
        raise Error.new("Choose Both, Pick-up or Drop-off", field: :trip, code: "not_in_list") unless SchoolRiderAbsence::TRIPS.include?(trip)
        raise Error.new("Choose Sick, Away or Other", field: :reason, code: "not_in_list") unless SchoolRiderAbsence::APP_REASONS.key?(reason)
        raise Error.new("Keep the note under #{MAX_NOTE} characters", field: :note) if note.length > MAX_NOTE
        return if trip == "both" || sessions(kid).include?(trip)

        raise Error.new("#{kid.dependant.first_name} has no #{trip == 'am' ? 'pick-up' : 'drop-off'} bus", field: :trip)
      end

      def check_day!(kid, cal, date, trip)
        today = Date.current
        return answer_today!(kid, trip) if date == today
        raise Error.new("#{self.class.label(date)} has passed. Pick a day from today", field: :dates) if date < today
        raise Error.new("Pick a day within the next #{AHEAD} days", field: :dates) if date > today + AHEAD
        raise Error.new("There is no bus on #{self.class.label(date)}. Pick a school day with a bus", field: :dates) unless cal.bus_day?(date) && on_list?(kid, date)

        closed!(date)
      end

      # Today only for the afternoon the child asked about, until the bus leaves school (Q17 = a).
      def answer_today!(kid, trip)
        @answer_leg = ConvoyApp::Child::AskParent.answerable(kid.dependant, kid.school) or raise Error.new("For today, call the bus attendant", code: "call_attendant")
        return if trip == "pm"

        raise Error.new("For today, only #{kid.dependant.first_name}'s afternoon bus (Drop-off) can be set", field: :trip)
      end

      # Same-day change: the run's driver gets a bell line + push, and the Driver app / watchers refetch the run.
      def crew_told!(kid, leg)
        occ = leg.occ or return
        if occ.driver_id || occ.operator_driver_id
          note = DriverNotification.create!(company_id: occ.company_id, driver_id: occ.driver_id, operator_driver_id: occ.operator_driver_id,
                                            kind: "run_changed", title: "Passenger change",
                                            body: "#{kid.dependant.name} does not need the bus on #{DriverApp::RunNotifications.title_of(occ)} today, " \
                                                  "#{occ.start_time_hm} (Bus Not Required from the parent).",
                                            occurrence_id: occ.id, occurrence_date: occ.date)
          Realtime.notifications_changed([ { driver_id: occ.driver_id, operator_driver_id: occ.operator_driver_id } ])
          Push.later("driver", [ note.id ])
        end
        Realtime.runs_changed([ occ ])
      end

      def closed!(date)
        return if self.class.open?(date)

        raise Error.new("For today, call the bus attendant", code: "call_attendant") if date <= Date.current

        raise Error.new("Changes for #{self.class.label(date)} closed at 20:00 on #{self.class.label(date - 1)}. Call the bus attendant", field: :dates, code: "closed")
      end

      # The HTML's "Bus not required recorded" line, for the adult who saved it (already read; not pushed).
      def recorded!(kid, days, reason)
        AppNotification.create!(app_account: @account, company_id: kid.company.id, kind: "absence_recorded", title: "Bus not required recorded",
                                body: "#{kid.dependant.name}, #{self.class.join(days)}. #{SchoolRiderAbsence::APP_REASONS[reason]}.",
                                dependant_id: kid.dependant.id, target: "bus_not_required", target_id: kid.dependant.id,
                                dedupe_key: "absence:#{SecureRandom.uuid}", read_at: Time.current)
        Realtime.alerts_changed([ @account.id ])
      end
    end
  end
end
