# Convoy App › Contact › Report an Issue (the HTML's submitIssue): a riding child, the trip (Pick-up, Drop-off, Other),
# what happened (7 categories), details (required) and one optional photo, saved for the company that runs the child's
# bus as app_issue_reports (code IS-0001 per company; no Convoy OS screen yet, R22). The adult who sent it gets the
# HTML's inbox line "Issue reported | IS-0001", already read.
#   ReportIssue.call(member:, params:) → { report, message, reply }
module ConvoyApp
  module Parents
    class ReportIssue < ApplicationService
      MAX_DETAILS = 2000

      def initialize(member:, params:)
        @household = member.household
        @account = member.app_account
        @params = params
      end

      def call
        kid = child!
        trip = @params[:trip].to_s
        category = @params[:category].to_s
        details = @params[:details].to_s.strip
        raise Error.new("Choose Pick-up, Drop-off or Other", field: :trip, code: "not_in_list") unless AppIssueReport::TRIPS.key?(trip)
        raise Error.new("Choose what happened", field: :category, code: "not_in_list") unless AppIssueReport::CATEGORIES.key?(category)
        raise Error.new("Add a few details so the transport company knows what happened", field: :details, code: "required") if details.empty?
        raise Error.new("Keep the details under #{MAX_DETAILS} characters", field: :details) if details.length > MAX_DETAILS

        Parents.within(kid.company) do
          name = kid.company.short_name.presence || kid.company.name
          report = AppIssueReport.transaction do
            r = AppIssueReport.create!(code: AppIssueReport.next_code, school: kid.school, household: @household, dependant: kid.dependant,
                                       app_account: @account, rid: kid.rider.rid, child_name: kid.dependant.name, trip:, category:, details:,
                                       photo: photo, reported_by_name: @account.display_name)
            reported!(r, kid, name)
            r
          end
          { report: Contact.report(report), message: "Report sent to #{name}",
            reply: "#{name} replies within 1 working day. You will find the reply under Alerts." }
        end
      end

      private

      def child!
        id = @params[:dependant_id].presence or raise Error.new("Choose the child", field: :dependant_id, code: "required")
        RiderRequest.kids(@household).find { it.dependant.id == id.to_i } || raise(Error.new("Choose a child who rides the school bus", field: :dependant_id))
      end

      def photo = @params[:photo].respond_to?(:original_filename) ? @params[:photo] : nil

      def reported!(report, kid, name)
        AppNotification.create!(app_account: @account, company_id: kid.company.id, kind: "issue_reported", title: "Issue reported | #{report.code}",
                                body: "#{report.category_label} | #{report.child_name} | #{report.trip_label}. #{name} replies within 1 working day.",
                                dependant_id: kid.dependant.id, target: "contact", dedupe_key: "issue:#{report.company_id}:#{report.code}", read_at: Time.current)
        Realtime.alerts_changed([ @account.id ])
      end
    end
  end
end
