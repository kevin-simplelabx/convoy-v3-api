# Set Up School Bus > Calendar > Upload a Calendar (Convoy AI): a school's yearly calendar (PDF, photo, Excel or pasted text)
# read into the terms (or semesters) and the holidays, for the user to review. Nothing is saved: the screen puts the result
# into the wizard answers (`terms`, `holidays`, `label`) and saves them with the step.
module Ai
  module Readers
    class SchoolCalendar < Base
      S = Ai::Schema
      LABELS = %w[Term Semester].freeze

      ask <<~TEXT
        This should be a school's academic calendar for one year (terms or semesters, school holidays and public holidays),
        for example a Ministry of Education or international school calendar in Singapore. Read it and fill every key:
        is_calendar (true or false), label ("Term" when the year has terms, "Semester" when it has two semesters), terms (one
        per term or semester in order: starts_on and ends_on, the first and last day of school, YYYY-MM-DD), holidays (one per
        holiday or closure that falls inside a term, such as a public holiday, Teachers' Day or a school-closed day: name,
        starts_on, ends_on, YYYY-MM-DD, the same date for a single day). Do not list the breaks between terms as holidays. Use
        the calendar's own dates, not the dates of another year. Use an empty string for anything not shown. Do not guess.
      TEXT
      reply S.object(
        is_calendar: :boolean, label: S.enum(*LABELS, ""),
        terms: S.array(S.object(starts_on: :string, ends_on: :string)),
        holidays: S.array(S.object(name: :string, starts_on: :string, ends_on: :string))
      )
      thinking :low

      def clean(r)
        raise ApplicationService::Error, "This does not look like a school calendar" if r[:is_calendar] == false

        terms = Array(r[:terms]).filter_map do |t|
          from = date(t[:starts_on])
          to = date(t[:ends_on])
          { starts_on: from, ends_on: to } if from && to && from <= to
        end.sort_by { it[:starts_on] }
        raise ApplicationService::Error, "No terms found in the calendar" if terms.empty?

        { label: label(r[:label], terms.size), year: terms.first[:starts_on][0, 4].to_i, terms:, holidays: holidays(r[:holidays]) }
      end

      private

      # The model's label, else worked out from the count (2 = Semester).
      def label(value, count) = LABELS.include?(value) ? value : (count == 2 ? "Semester" : "Term")

      def holidays(list)
        Array(list).filter_map do |h|
          name = str(h[:name])
          from = date(h[:starts_on])
          next unless name && from

          to = date(h[:ends_on])
          { name:, starts_on: from, ends_on: to && to >= from ? to : from }
        end.uniq.sort_by { [ it[:starts_on], it[:name] ] }
      end
    end
  end
end
