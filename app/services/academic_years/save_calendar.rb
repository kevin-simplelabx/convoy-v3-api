# Save Calendar (Terms & Semesters): operating days, semesters (2) or terms (3 / 4) with their dates in order inside the
# year, CCA / ASA periods (the terms' dates, or their own), then locks the calendar. School Bus runs of the school follow.
module AcademicYears
  class SaveCalendar < ApplicationService
    def initialize(year, params, user:)
      @year = year
      @params = params
      @user = user
    end

    def call
      SchoolSetup.ensure_unlocked!(school: @year.school, year: @year, section: :calendar)
      AcademicYear.transaction do
        @year.assign_attributes(@params.slice(:operating_days, :structure, :period_count, :cca_same_as_terms))
        @year.operating_days = Array(@year.operating_days).map(&:to_i).select { it.between?(1, 7) }.uniq.sort
        rows = Array(@params[:terms]).first(@year.period_count)
        check!(rows)
        @year.save!
        @year.terms.delete_all
        rows.each.with_index(1) do |t, i|
          @year.terms.create!(position: i, starts_on: t[:starts_on], ends_on: t[:ends_on],
                              cca_starts_on: @year.cca_same_as_terms ? nil : t[:cca_starts_on], cca_ends_on: @year.cca_same_as_terms ? nil : t[:cca_ends_on])
        end
        SchoolSetup.lock!(school: @year.school, year: @year, section: :calendar, user: @user)
      end
      AcademicYears.resync(@year.school)
      @year.reload
    end

    private

    def check!(rows)
      raise Error.new("Pick at least one operating day of the week", field: :operating_days) if @year.operating_days.empty?
      raise Error.for(@year) unless @year.valid?
      raise Error.new("This year needs #{@year.period_count} #{@year.period_label.downcase.pluralize}. Add the first and last day of each", field: :terms) if rows.size < @year.period_count

      last_end = nil
      rows.each.with_index(1) do |t, i|
        name = "#{@year.period_label} #{i}"
        from = date(t[:starts_on], name, "terms[#{i - 1}].starts_on")
        to = date(t[:ends_on], name, "terms[#{i - 1}].ends_on")
        raise Error.new("#{name} needs a first and a last day. Pick both", field: "terms[#{i - 1}].#{from ? 'ends_on' : 'starts_on'}") unless from && to
        raise Error.new("#{name} ends on #{Company.date_text(to)}, before it starts on #{Company.date_text(from)}. Change one of the dates", field: "terms[#{i - 1}].ends_on") if to < from
        raise Error.new("#{name} starts on #{Company.date_text(from)}, before #{@year.period_label} #{i - 1} ends on #{Company.date_text(last_end)}. Pick a later first day", field: "terms[#{i - 1}].starts_on") if last_end && from <= last_end
        raise Error.new("#{name} must be inside AY #{@year.key} (#{span}). Change its dates", field: "terms[#{i - 1}].#{from < @year.starts_on ? 'starts_on' : 'ends_on'}") if from < @year.starts_on || to > @year.ends_on

        cca(t, name, "terms[#{i - 1}]") unless @year.cca_same_as_terms
        last_end = to
      end
    end

    def cca(t, name, at)
      from = date(t[:cca_starts_on], "#{name} CCA", "#{at}.cca_starts_on")
      to = date(t[:cca_ends_on], "#{name} CCA", "#{at}.cca_ends_on")
      raise Error.new("#{name} CCA / ASA needs a first and a last day. Pick both", field: "#{at}.#{from ? 'cca_ends_on' : 'cca_starts_on'}") unless from && to
      raise Error.new("#{name} CCA / ASA ends on #{Company.date_text(to)}, before it starts on #{Company.date_text(from)}. Change one of the dates", field: "#{at}.cca_ends_on") if to < from
      raise Error.new("#{name} CCA / ASA must be inside AY #{@year.key} (#{span}). Change its dates", field: "#{at}.#{from < @year.starts_on ? 'cca_starts_on' : 'cca_ends_on'}") if from < @year.starts_on || to > @year.ends_on
    end

    def span = "#{Company.date_text(@year.starts_on)} to #{Company.date_text(@year.ends_on)}"

    def date(value, name, field)
      value.present? ? Date.iso8601(value.to_s) : nil
    rescue Date::Error
      raise Error.new("#{name} has a date we cannot read. Enter dates like 2026-01-02", field:)
    end
  end
end
