class CalendarBlueprint < ApplicationBlueprint
  fields :name, :kind, :observed_holidays
  field(:morning_time) { |c| c.morning_time_hm }
  field(:afternoon_time) { |c| c.afternoon_time_hm }
  # V8-C4: the built-in MOE School Calendar (key "moe") is the same for every company and read only here (can_edit
  # false; Make a Copy = POST /calendars start_from: "moe"). terms = its School Terms, years_known = the years with
  # terms (a year missing = MOE has not announced it, or it is not in Convoy yet). Own calendars: [] and [].
  field(:built_in) { |c| c.built_in? }
  field(:key) { |c| c.key }
  field(:can_edit) { |c| !c.built_in? }
  field(:years_known) { |c| c.years_known }
  field(:terms) { |c| c.term_days.map { |t| { id: t.id, label: t.label, starts_on: t.starts_on, ends_on: t.ends_on } } }
  # Pass trips_count: { calendar_id => n } (index) for "N trips use it".
  field(:trips_count, if: ->(_name, _c, options) { options.key?(:trips_count) }) { |c, options| options[:trips_count][c.id].to_i }

  # Pass year: to keep only the days touching that year (terms are in `terms`, not here).
  view :with_days do
    field(:days) do |c, options|
      days = c.days.reject(&:term?).sort_by(&:starts_on)
      if (year = options[:year])
        days = days.select { |d| d.starts_on <= Date.new(year, 12, 31) && d.ends_on >= Date.new(year) }
      end
      CalendarDayBlueprint.render_as_hash(days)
    end
  end
end
