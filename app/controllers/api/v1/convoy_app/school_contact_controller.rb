# Convoy App › Contact: the transport company's office, today's crew, and Report an Issue (saved for the company; no
# Convoy OS screen yet). Any adult of the Family.
module Api
  module V1
    module ConvoyApp
      class SchoolContactController < SchoolBaseController
        # GET /app/school/contact → { companies, crew, form { children, trips, categories }, recent }
        def show
          render json: { data: ::ConvoyApp::Parents::Contact.call(member: current_member) }
        end

        # POST /app/school/issues (multipart) { dependant_id, trip: am|pm|other, category, details, photo } → 201 { report, message, reply }
        def create
          attrs = params.permit(:dependant_id, :trip, :category, :details, :photo)
          render json: { data: ::ConvoyApp::Parents::ReportIssue.call(member: current_member, params: attrs) }, status: :created
        end
      end
    end
  end
end
