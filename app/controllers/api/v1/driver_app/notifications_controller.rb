# Convoy Driver app › the bell (Notifications): the driver's lines at the picked company for the last 30 days, newest
# first, with the unread count for the red dot, plus the lines of the account itself whichever company is picked (even
# none): connection requests from any company and Welcome. An Acknowledge notice stays unread until acknowledged; a
# request stays unread until answered. `important` marks what the page's Important block shows.
module Api
  module V1
    module DriverApp
      class NotificationsController < BaseController
        KEEP = 30.days
        LIMIT = 100

        # GET /driver/notifications → { data: [line], meta: { unread } }
        def index
          recent = scope.where(created_at: KEEP.ago..)
          # no tenant: the account's own lines (requests) belong to other companies than the picked one, or to none
          list = ActsAsTenant.without_tenant { recent.includes(:vehicle, :notice, :company).order(created_at: :desc, id: :desc).limit(LIMIT).to_a }
          recipients = notice_recipients(list)
          openable = current_membership ? ::DriverApp::Runs.openable_ids(current_membership, list.filter_map { [ it.occurrence_id, it.occurrence_date ] if it.occurrence_id }.uniq) : []
          requests = requests_of(list)
          lines = DriverNotificationBlueprint.render_as_hash(list, recipients:, openable:, requests:, changes: changes_of(list))
          render json: { data: lines, meta: { unread: recent.unread.count, important: lines.count { it[:important] } } }
        end

        # POST /driver/notifications/:id/read
        def read
          line = scope.find(params[:id])
          mark_read(scope.where(id: line.id))
          head :no_content
        end

        # POST /driver/notifications/read_all
        def read_all
          mark_read(scope.unread)
          head :no_content
        end

        private

        # The picked company's lines and the account's own (requests, Welcome); no tenant filter, the ids are the driver's.
        def scope
          mine = current_membership ? DriverNotification.for_member(current_membership).select(:id) : DriverNotification.unscoped.none
          DriverNotification.unscoped.where(id: mine).or(DriverNotification.unscoped.where(id: DriverNotification.account_lines(current_account).select(:id)))
        end

        def notice_recipients(list)
          return {} unless current_membership

          DriverNoticeRecipient.where(driver_notice_id: list.filter_map(&:driver_notice_id), **DriverNotification.member_key(current_membership)).index_by(&:driver_notice_id)
        end

        # { line id => the company record the request is on }, with the company and the office user who sent it.
        def requests_of(list)
          lines = list.select { it.kind == "connection_request" }
          ActsAsTenant.without_tenant do
            own = Driver.unscoped.where(id: lines.filter_map(&:driver_id)).includes(:company, :requested_by).index_by(&:id)
            managed = OperatorDriver.unscoped.where(id: lines.filter_map(&:operator_driver_id)).includes(:company, :requested_by).index_by(&:id)
            lines.to_h { [ it.id, it.driver_id ? own[it.driver_id] : managed[it.operator_driver_id] ] }.compact
          end
        end

        # { route change id => { seen_at:, open: } } (V9-D1).
        def changes_of(list)
          ids = list.select { it.kind == "route.changed" || it.kind == "route.changed_now" }.flat_map { |n| n.params["changes"].filter_map { it["id"] } }.uniq
          current_membership && ids.any? ? ::DriverApp::ChangeMarks.new(current_membership).states(ids) : {}
        end

        # Not the Acknowledge notices: those are read when acknowledged.
        def mark_read(lines)
          ack = DriverNotice.where(kind: "ack").select(:id)
          lines.where(read_at: nil).where("driver_notice_id IS NULL OR driver_notice_id NOT IN (?)", ack).update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        end
      end
    end
  end
end
