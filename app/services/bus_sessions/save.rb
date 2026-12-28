# Bus Sessions › Save & Lock (needs the year's calendar locked): every session with its days (operating days only),
# times and day variants. To school: arrival window. To home / CCA: dismissal, departure and the window buses arrive at
# the school in (before departure, as the prototype's Bus Sessions check; V7-K1 fixed the reversed rule).
module BusSessions
  class Save < ApplicationService
    TIMES = %i[arrive_from arrive_to dismissal depart].freeze

    def initialize(year, sessions, user:)
      @year = year
      @sessions = Array(sessions)
      @user = user
    end

    def call
      school = @year.school
      raise Error, "Save and lock the Terms & Semesters first" unless SchoolSetup.locked?(school:, year: @year, section: :calendar)

      SchoolSetup.ensure_unlocked!(school:, year: @year, section: :sessions)
      raise Error.new("Add at least one session", field: :sessions) if @sessions.empty?

      BusSession.transaction do
        @year.bus_sessions.destroy_all
        @sessions.each.with_index(1) { |s, i| create(s, i) }
        distinct!(@year.bus_sessions.reload.map(&:name))

        SchoolSetup.lock!(school:, year: @year, section: :sessions, user: @user)
      end
    end

    private

    def distinct!(names)
      keys = names.map(&:downcase)
      i = keys.each_index.find { keys.index(keys[it]) < it } or return

      raise Error.new("Two sessions are called #{names[i]}. Give each session its own name", field: "sessions[#{i}].name")
    end

    def create(s, i)
      label = s[:name].presence || "Session #{i}"
      at = "sessions[#{i - 1}]"
      days = days(s[:days], label, at)
      session = @year.bus_sessions.create!(s.slice(:name, :direction, :service, :max_journey_minutes, :notes, *TIMES)
                                            .merge(position: i, cca: s[:cca] || false, days:))
      check_times!(session, label, at)
      taken = []
      Array(s[:variants]).each.with_index(1) do |v, k|
        vdays = days(v[:days], "#{label} Different Timing #{k}", "#{at}.variants[#{k - 1}]")
        raise Error.new("#{label} Different Timing #{k}: pick only days the session runs", field: "#{at}.variants[#{k - 1}].days") unless (vdays - days).empty?
        raise Error.new("#{label} Different Timing #{k}: a day is already in another timing. Untick it", field: "#{at}.variants[#{k - 1}].days") if taken.intersect?(vdays)

        taken.concat(vdays)
        variant = session.variants.create!(v.slice(*TIMES).merge(position: k, days: vdays))
        check_times!(variant, "#{label} Different Timing #{k}", "#{at}.variants[#{k - 1}]", home: session.to_home?)
      end
    rescue ActiveRecord::RecordInvalid => e
      raise Error.new("#{label}: #{ErrorFields.message(e.record)}", fields: ErrorFields.from(e.record, prefix: at))
    end

    def days(list, label, path)
      days = Array(list).map(&:to_i).uniq.sort
      raise Error.new("#{label}: pick at least one day", field: "#{path}.days") if days.empty?
      raise Error.new("#{label}: pick operating days of the school only", field: "#{path}.days") unless (days - @year.operating_days).empty?

      days
    end

    def check_times!(row, label, path, home: row.respond_to?(:to_home?) && row.to_home?)
      raise Error.new("#{label}: set the start and end of the arrival window", field: "#{path}.#{row.arrive_from ? 'arrive_to' : 'arrive_from'}") unless row.arrive_from && row.arrive_to
      raise Error.new("#{label}: the arrival window ends at #{TimeText.hm(row.arrive_to)}, not after it starts at #{TimeText.hm(row.arrive_from)}. Change one of the times", field: "#{path}.arrive_to") unless row.arrive_to > row.arrive_from
      return unless home

      raise Error.new("#{label}: set the dismissal and departure times", field: "#{path}.#{row.dismissal ? 'depart' : 'dismissal'}") unless row.dismissal && row.depart
      raise Error.new("#{label}: departure #{TimeText.hm(row.depart)} is before dismissal #{TimeText.hm(row.dismissal)}. Pick a later departure", field: "#{path}.depart") if row.depart < row.dismissal
      raise Error.new("#{label}: buses arrive from #{TimeText.hm(row.arrive_from)}, after they leave at #{TimeText.hm(row.depart)}. Make the arrival window earlier", field: "#{path}.arrive_from") if row.arrive_from > row.depart
    end
  end
end
