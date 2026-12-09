# Finance > Invoice Log (V3 F3): one item per change finance must make in their own accounting software (Manual invoicing):
# To Do / Done tabs, search, Mark Done (the number in their software + a note), Undo. Shown in the Finance flyout with
# Manual invoicing, or while items are still open (summary: open count for "Invoice Log (2)").
module Api
  module V1
    class InvoiceLogController < BaseController
      INCLUDES = [ :client, :booking, :client_invoice, :created_by, :done_by ].freeze

      # GET /finance/invoice_log?tab=open|done&q= — newest first; q = title, sub, client, booking number, reference.
      def index
        authorize :finance, :index?
        tab = %w[open done].include?(params[:tab]) ? params[:tab] : "open"
        list = InvoiceLogItem.where(status: tab).includes(INCLUDES).order(created_at: :desc, id: :desc)
        if params[:q].present?
          q = "%#{InvoiceLogItem.sanitize_sql_like(params[:q].strip)}%"
          list = list.left_joins(:client, :booking)
                     .where("invoice_log_items.title ILIKE :q OR invoice_log_items.sub ILIKE :q OR invoice_log_items.reference ILIKE :q " \
                            "OR clients.name ILIKE :q OR bookings.number ILIKE :q", q:)
        end
        pagy, page = pagy(list)
        render json: { data: InvoiceLogItemBlueprint.render_as_hash(page),
                       meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages, tab:, **InvoiceLog.summary } }
      end

      # GET /finance/invoice_log/summary — the Finance flyout: shown, open_count, done_count, mode.
      def summary
        authorize :finance, :index?
        render json: { data: InvoiceLog.summary }
      end

      # POST /finance/invoice_log/:id/done { reference, note }
      def done
        authorize :finance, :update?
        render_item InvoiceLog::MarkDone.call(item: find_item, user: current_user, reference: params[:reference], note: params[:note])
      end

      # POST /finance/invoice_log/:id/undo
      def undo
        authorize :finance, :update?
        render_item InvoiceLog::Undo.call(item: find_item, user: current_user)
      end

      private

      def find_item = InvoiceLogItem.find(params[:id])

      def render_item(item)
        render json: { data: InvoiceLogItemBlueprint.render_as_hash(InvoiceLogItem.includes(INCLUDES).find(item.id)), meta: InvoiceLog.summary }
      end
    end
  end
end
