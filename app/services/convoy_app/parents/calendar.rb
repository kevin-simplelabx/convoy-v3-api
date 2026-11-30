# Convoy App › School Calendar (read only, the HTML's cal page): the school of a riding child, from its academic-year
# calendar in Convoy OS (Schools & Year Setup: terms, holidays, special days) and the company's public holidays. A month
# grid (weekdays with an entry) and Coming Up (runs of days from today, 5 months, as the HTML). One school at a time;
# `schools` lists the riding children's schools (several when they are at different schools or companies).
#   Calendar.call(member:, school_id: nil, month: nil)
module ConvoyApp
  module Parents
    class Calendar < ApplicationService
      AHEAD = 5.months
      NOTE = "From the school's calendar, kept by %s. Afternoon buses move with Early Dismissal; morning buses move with Late Arrival.".freeze

      def initialize(member:, school_id: nil, month: nil)
        @household = member.household
        @school_id = school_id.presence&.to_i
        @month = month
      end

      def call
        kids = RiderRequest.kids(@household)
        schools = kids.uniq { it.school.id }
        return { schools: [], school: nil } if schools.empty?

        kid = @school_id ? schools.find { it.school.id == @school_id } || raise(ActiveRecord::RecordNotFound) : schools.first
        Parents.within(kid.company) { page(kid, schools) }
      end

      private

      def page(kid, schools)
        school = kid.school
        today = Date.current
        years = school.academic_years.reorder(:starts_on).to_a
        first = [ years.first&.starts_on, today ].compact.min.beginning_of_month
        last = [ years.last&.ends_on, today + AHEAD ].compact.max.beginning_of_month
        m = (month_of(@month) || today.beginning_of_month).clamp(first, last)
        to = today + AHEAD
        cal = SchoolDays.new(school, [ m, today ].min, [ m.end_of_month, to ].max + 60)
        { schools: schools.map { { id: it.school.id, name: it.school.name, company: Parents.company_json(it.company) } },
          school: { id: school.id, name: school.name, year: AcademicYear.default_for(school, today)&.key },
          company: Parents.company_json(kid.company),
          month: m.strftime("%Y-%m"), months: { first: first.strftime("%Y-%m"), last: last.strftime("%Y-%m") },
          days: cal.days(m, m.end_of_month).map { day(it, today) },
          coming_up: cal.runs(today, to).map { run(it, cal) },
          note: format(NOTE, kid.company.short_name.presence || kid.company.name) }
      end

      def month_of(text)
        Date.strptime(text.to_s, "%Y-%m")
      rescue Date::Error
        nil
      end

      def day(d, today) = { date: d.date, kind: d.kind, label: d.label, sub: d.sub, bus: d.bus, today: d.date == today }

      # A no-bus run says when the bus comes back; a week or longer also says it in the bus line (the HTML's "No bus.
      # Service resumes Mon 4 Jan 2027").
      def run(r, cal)
        resumes = r[:kind] == "changed" ? nil : (1..60).map { r[:to] + it }.find { cal.bus_day?(it) }
        long = resumes && r[:to] - r[:from] >= 7
        r.merge(title: "#{r[:label]} · #{r[:from].strftime('%b')}",
                range: r[:to] > r[:from] ? "#{r[:from].strftime('%-d %b')} to #{r[:to].strftime('%-d %b %Y')}" : nil,
                resumes_on: resumes,
                bus: long ? "No bus. Service resumes #{resumes.strftime('%a %-d %b %Y')}" : r[:bus])
      end
    end
  end
end
