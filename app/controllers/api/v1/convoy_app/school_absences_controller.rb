# Convoy App › Bus Not Required: a riding child's month, the upcoming days, add (replaces the same date) and remove; a day
# closes at 20:00 the day before (company time). Any adult of the Family.
module Api
  module V1
    module ConvoyApp
      class SchoolAbsencesController < SchoolBaseController
        # GET /app/school/absences?dependant_id=&month=YYYY-MM → { kids, child, company, month, months, days, cutoff, upcoming, options }
        def index
          render json: { data: absences.show(dependant_id: params[:dependant_id], month: params[:month]) }
        end

        # POST /app/school/absences { absence: { dependant_id, dates: [YYYY-MM-DD], trip: both|am|pm, reason: sick|away|other, note } }
        #   → 201 the page for the first date's month + message
        def create
          attrs = params.expect(absence: [ :dependant_id, :trip, :reason, :note, { dates: [] } ])
          render json: { data: absences.save(dependant_id: attrs[:dependant_id], dates: attrs[:dates], trip: attrs[:trip], reason: attrs[:reason], note: attrs[:note]) },
                 status: :created
        end

        # DELETE /app/school/absences/:id → the page for that date's month + message ("Removed. Bus resumes Wed 2 Dec")
        def destroy
          render json: { data: absences.remove(params[:id].to_i) }
        end

        private

        def absences = ::ConvoyApp::Parents::Absences.new(current_member)
      end
    end
  end
end
