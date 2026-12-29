# Finance > Client Invoices: Ready to Invoice (by billing entity), Ad Hoc Trips, invoices and credit notes (tabs),
# Create Draft / Invoice Now, the invoice dialog (edit draft, Issue, Void, delete draft).
module Api
  module V1
    class ClientInvoicesController < BaseController
      INCLUDES = [ :client, :invoice, :booking, :log_item, { lines: { runs: :waived_by }, payments: :recorded_by, credit_notes: [], sends: :sent_by } ].freeze

      # GET /finance/invoices?tab=drafts|in_log|unpaid|paid|void|credit_notes&client_id=&q=
      # in_log = invoices waiting in the Invoice Log (Manual invoicing, V3 F3: no number yet).
      def index
        authorize :finance, :index?
        list = ClientInvoiceList.new(params)
        render_page list.rows, ClientInvoiceBlueprint, meta: { tab: list.tab, counts: list.counts }
      end

      # GET /finance/invoices/ready?month=2026-10 — Ready to Invoice, one row per billing entity.
      def ready
        authorize :finance, :index?
        entities = ClientInvoices::Billable.call(month:)
        drafts = ClientInvoice.draft.invoice.group(:client_id, :client_site_id).count
        render json: { data: entities.sort_by(&:name).map { |e| ready_row(e, drafts) }, meta: { month: month.strftime("%Y-%m") } }
      end

      # GET /finance/invoices/ad_hoc — one-off trips of the last 90 days and to come with runs not billed yet: one row per
      # billed party (V7-R1; `client` is the party billed).
      def ad_hoc
        authorize :finance, :index?
        trips = Trip.kept.one_off.includes(:trip_revisions).where(starts_on: (Date.current - 90)..).order(starts_on: :desc).limit(60)
        rows = trips.flat_map do |t|
          ClientInvoices::Billable.call(trip: t).select { |e| e.bill.any? || e.fees.any? }.map do |e|
            { trip_id: t.id, ref: t.decorate.trip_id, title: t.title, client: { id: e.client.id, name: e.client.name }, date: t.starts_on,
              amount: e.amount, done: t.starts_on < Date.current, client_site_id: e.site&.id }
          end
        end
        render json: { data: rows.first(12) }
      end

      # GET /finance/invoices/summary?month= — KPIs and aging.
      def summary
        authorize :finance, :index?
        render json: { data: ClientInvoices::Report.call(month: params[:month].present? ? month : Date.current) }
      end

      # GET /finance/invoices/clients — balance by billing entity.
      def clients
        authorize :finance, :index?
        render json: { data: ClientInvoices::Report.new.clients }
      end

      # GET /finance/invoices/statement?client_id=&client_site_id= — Statement of Account.
      def statement
        authorize :finance, :show?
        client = Client.kept.managed.find(params.require(:client_id))
        site_id = params[:client_site_id].presence&.to_i
        render json: { data: ClientInvoices::Report.new.statement(client_id: client.id, client_site_id: site_id)
                               .merge(client: { id: client.id, name: client.name }, client_site_id: site_id, date: Date.current) }
      end

      # POST /finance/invoices/:id/payments { paid_on, amount, method, reference }
      def pay
        authorize :finance, :update?
        money.pay!(**params.permit(:paid_on, :amount, :method, :reference).to_h.symbolize_keys)
        render_invoice find_invoice
      end

      # POST /finance/invoices/:id/credit_note { amount, reason }
      def credit
        authorize :finance, :update?
        money.credit!(amount: params.require(:amount), reason: params[:reason])
        render_invoice find_invoice
      end

      # POST /finance/invoices/:id/send { to: [], cc: [] } — recorded only.
      def send_invoice
        authorize :finance, :update?
        money.send!(to: params[:to], cc: params[:cc])
        render_invoice find_invoice
      end

      def show
        authorize :finance, :show?
        render_invoice find_invoice
      end

      # POST /finance/invoices { client_id, client_site_id, month } (Create Draft) or { trip_id[, client_id] } (Invoice Now; client_id = a billed party, V7-R1)
      def create
        authorize :finance, :create?
        trip = params[:trip_id].present? ? Trip.kept.includes(:parties).find(params[:trip_id]) : nil
        client = trip ? invoice_now_party(trip) : Client.kept.managed.find(params.require(:client_id))
        site = trip ? trip.client_site&.then { |s| s.own_billing? && s.client_id == client.id ? s : nil } : client.sites.find_by(id: params[:client_site_id])
        invoice = ClientInvoices::Draft.call(client:, site:, trip:, month: trip ? nil : month, user: current_user)
        render_invoice invoice, status: :created
      end

      # PATCH /finance/invoices/:id { invoice: { bill_to_name, …, manual_lines: [], remove_line_ids: [],
      #                                          waivers: [{ run_id, reason }] (cancellation fees waived; the rest billed) } }
      def update
        authorize :finance, :update?
        render_invoice edit.update(invoice_params)
      end

      # Issue (Convoy Invoices: numbered) or Add to Invoice Log (Manual: waits there with no number).
      def issue
        authorize :finance, :update?
        render_invoice edit.issue!
      end

      def void
        authorize :finance, :update?
        render_invoice edit.void!
      end

      def destroy
        authorize :finance, :destroy?
        edit.destroy!
        head :no_content
      end

      private

      # Invoice Now bills one party of the trip (V7-R1): `client_id` picks a billed party (the Ad Hoc Trips row's client),
      # else the first billed one (or the trip's client when none is billed).
      def invoice_now_party(trip)
        billed = trip.billed_parties.map(&:client_id)
        id = params[:client_id].blank? ? billed.first || trip.client_id : billed.find { it == params[:client_id].to_i }
        raise ApplicationService::Error.new("This client is not billed for the trip, so there is nothing to invoice them. Pick one of the clients the trip bills", field: :client_id) unless id

        Client.kept.find(id)
      end

      def find_invoice = @invoice ||= ClientInvoice.includes(INCLUDES).find(params[:id])
      def edit = ClientInvoices::Edit.new(invoice: find_invoice, user: current_user)
      def money = ClientInvoices::Money.new(invoice: find_invoice, user: current_user)

      def month
        @month ||= Date.strptime(params[:month].presence || Date.current.prev_month.strftime("%Y-%m"), "%Y-%m")
      rescue Date::Error
        raise ApplicationService::Error.new("#{params[:month]} is not a month. Enter it like 2026-11", field: :month)
      end

      def invoice_params
        params.expect(invoice: [ *ClientInvoices::Edit::FIELDS, { remove_line_ids: [], waivers: [ %i[run_id reason] ] },
                                 { manual_lines: [ %i[ref description details period_text quantity unit_price amount] ] },
                                 { lines: [ %i[id ref description details period_text quantity amount] ] } ])
      end

      def ready_row(e, drafts)
        { client_id: e.client.id, client_site_id: e.site&.id, name: e.name, trips: e.trips_count,
          runs: e.bill.size, cancellation_fees: e.fees.size, amount: e.amount, drafts_open: drafts[e.key].to_i,
          blocked: e.blocked.map { |o, why| { date: o.date, trip_label: o.trip_label, reason: why } } }
      end

      def render_invoice(invoice, status: :ok)
        render_data ClientInvoice.includes(INCLUDES).find(invoice.id), ClientInvoiceBlueprint, view: :detail, status:, manual: FinanceSetting.manual?
      end
    end
  end
end
