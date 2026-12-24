# HR > Audit Log: every change to pay, bonuses, points and rewards, with who made it and when (read only).
module Api
  module V1
    class PayAuditLogController < BaseController
      # GET /pay/audit_log?q=&action_type=&item=&page=
      def index
        authorize :pay, :index?
        audits = PayAuditLogQuery.new(q: params[:q], action: params[:action_type], item: params[:item]).rows
        render_page(audits, meta: { actions: Pay::AuditLog::ACTIONS, items: Pay::AuditLog::ITEM_LABELS }) { Pay::AuditLog.call(it) }
      end
    end
  end
end
