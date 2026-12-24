# Finance › School Bus Collections (port of cfinVals 'cfcol'): the issued School Bus bills of every school the user may
# open (or one), worked out for today in SQL (SchoolBillList): totals (Billed, Collected, Outstanding, Overdue), a line
# per school and the counts per status. The bills themselves are paged by the controller from a SchoolBillList with schools:.
module SchoolBills
  class Company < ApplicationService
    def initialize(schools, today: Date.current)
      @schools = schools.to_a
      @today = today
    end

    def call
      all = SchoolBillList.new(schools: @schools, today: @today)
      { kpis: all.kpis, counts: all.counts,
        by_school: @schools.sort_by(&:name).map { |s| SchoolBillList.new(s, today: @today).kpis.merge(school_id: s.id, name: s.name) } }
    end
  end
end
