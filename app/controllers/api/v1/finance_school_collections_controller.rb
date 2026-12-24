# Finance › School Bus Collections: the School Bus bills of every school the user may open, with totals and a line per
# school; each bill opens in its school's Collections.
module Api
  module V1
    class FinanceSchoolCollectionsController < BaseController
      # GET /finance/school_collections?school_id=&status=&q=&page=&limit= — paged, newest first; meta: kpis, by_school, counts (whole list), schools.
      def index
        authorize :finance, :index?
        all = policy_scope(School).order(:name).to_a
        schools = params[:school_id].present? ? all.select { it.id == params[:school_id].to_i } : all
        list = SchoolBillList.new(schools:, status: params[:status], q: params[:q])
        render_page(list.rows, meta: SchoolBills::Company.call(schools).merge(schools: all.map { { id: it.id, name: it.name } })) do |bills|
          list.calc(bills).map { SchoolBills::Present.row(it).merge(school_id: it.bill.school_id, school: it.bill.school.name) }
        end
      end
    end
  end
end
