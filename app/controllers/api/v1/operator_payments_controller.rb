# Finance > Operator Payments: Payment Requests (by operator), cost of a run, manual items, Approve and Set Pay Date,
# Ad Hoc Payment, Batches (pay date, cancel, payments, Mark All Paid, bank file and payment notices).
module Api
  module V1
    class OperatorPaymentsController < BaseController
      BATCH_INCLUDES = [ :created_by, :bank_file_by, { batch_operators: [ { operator: { bank: :branches } }, :lines, { payments: :recorded_by } ] } ].freeze

      # GET /finance/operator_pay/requests
      def requests
        authorize :finance, :index?
        items = OperatorPay::Due.call
        groups = items.group_by(&:operator).sort_by { |op, _| op.name }.map do |op, list|
          # V7-G1: a commission payee with no Managed Operator linked has operator id null and the client_id to link.
          { operator: { id: op.id, name: op.name }, client_id: op.try(:client)&.id, pays_by: op.decorate.pays_by,
            to_approve: list.select(&:ready).sum(0.to_d) { |i| i.amount.to_d }, not_ready: list.count { !it.ready },
            items: list.map { |i| i.to_h.except(:operator) } }
        end
        render json: { data: groups, meta: kpis(items) }
      end

      # PUT /finance/operator_pay/costs { ref: "run:<id>:<date>", amount } (empty amount: back to the cost worked out)
      def set_cost
        authorize :finance, :update?
        _, id, date = params.require(:ref).to_s.split(":")
        occ = TripOccurrence.find_by!(id:, date:)
        cost = OperatorCostOverride.find_or_initialize_by(occurrence_id: occ.id, occurrence_date: occ.date)
        if params[:amount].blank? # an empty cost removes the one set by hand
          cost.destroy! if cost.persisted?
        else
          cost.update!(amount: params[:amount], set_by: current_user)
        end
        head :no_content
      end

      # POST /finance/operator_pay/items { operator_id, description, item_on, amount, sign: pay | deduct }
      def create_item
        authorize :finance, :create?
        amount = params[:amount].to_d.abs
        raise ApplicationService::Error.new("Enter the amount, more than S$0. Use Deduct for money taken off the operator", field_code: "required", field: :amount) unless amount.positive?

        OperatorPayItem.create!(operator: Operator.kept.find(params.require(:operator_id)), description: params[:description], item_on: params[:item_on],
                                amount: params[:sign] == "deduct" ? -amount : amount, created_by: current_user)
        head :created
      end

      def destroy_item
        authorize :finance, :destroy?
        item = OperatorPayItem.find(params[:id])
        raise ApplicationService::Error.new("This item is already in a pay batch, so it cannot be deleted. Cancel the batch first, then delete the item", code: "in_batch") if OperatorPayBatchLine.exists?(ref: "item:#{item.id}")

        item.destroy!
        head :no_content
      end

      # POST /finance/operator_pay/approve { refs: [], pay_date } or { refs: [], batch_id }
      def approve
        authorize :finance, :update?
        render_batch service.approve!(refs: params[:refs], pay_date: params[:pay_date], batch_id: params[:batch_id]), status: :created
      end

      # POST /finance/operator_pay/ad_hoc { operator_id, pay_date, refs: [], extra: { description, amount } }
      def ad_hoc
        authorize :finance, :update?
        extra = params[:extra]&.permit(:description, :amount)&.to_h&.symbolize_keys
        render_batch service.ad_hoc!(operator: Operator.kept.find(params.require(:operator_id)), pay_date: params[:pay_date], refs: params[:refs], extra:),
                     status: :created
      end

      # GET /finance/operator_pay/batches
      def batches
        authorize :finance, :index?
        list = OperatorPayBatch.includes(BATCH_INCLUDES).order(pay_date: :desc, id: :desc)
        render json: { data: OperatorPayBatchBlueprint.render_as_hash(list) }
      end

      def batch
        authorize :finance, :show?
        render_batch find_batch
      end

      # PATCH /finance/operator_pay/batches/:id { pay_date, merge: true }
      def update_batch
        authorize :finance, :update?
        render_batch service.change_date!(find_batch, params.require(:pay_date), merge: ActiveModel::Type::Boolean.new.cast(params[:merge]))
      end

      def cancel_batch
        authorize :finance, :update?
        service.cancel!(find_batch)
        head :no_content
      end

      # DELETE /finance/operator_pay/batches/:id/operators/:batch_operator_id — Take out of batch → the batch, or 204 when
      # it had no other operator (the batch is gone).
      def remove_operator
        authorize :finance, :update?
        batch = find_batch
        left = service.remove_operator!(batch, batch.batch_operators.find(params[:batch_operator_id]))
        left ? render_batch(left) : head(:no_content)
      end

      # POST /finance/operator_pay/batches/:id/payments { batch_operator_id, paid_on, amount, method, reference }
      def pay
        authorize :finance, :update?
        bo = find_batch.batch_operators.find(params.require(:batch_operator_id))
        service.pay!(bo, paid_on: params[:paid_on], amount: params[:amount], method: params[:method], reference: params[:reference])
        render_batch find_batch
      end

      # POST /finance/operator_pay/batches/:id/mark_paid { paid_on, reference }
      def mark_paid
        authorize :finance, :update?
        service.mark_all_paid!(find_batch, paid_on: params[:paid_on], reference: params[:reference])
        render_batch find_batch
      end

      # POST /finance/operator_pay/batches/:id/bank_file { transfer_type: FAST | GIRO } → the batch + the CSV
      def bank_file
        authorize :finance, :update?
        batch = service.bank_file!(find_batch, transfer_type: params.require(:transfer_type))
        batch = OperatorPayBatch.includes(BATCH_INCLUDES).find(batch.id)
        render json: { data: OperatorPayBatchBlueprint.render_as_hash(batch, view: :detail).merge(csv: OperatorPay::Batches.csv(batch),
                                                                                                    filename: "#{batch.number}.csv") }
      end

      # GET /finance/operator_pay/batches/:id/bank_file.csv — Download Again
      def download_bank_file
        authorize :finance, :show?
        batch = find_batch
        raise ApplicationService::Error.new("There is no bank file for #{batch.number} yet. Make the bank file first, then download it again", code: "no_bank_file") unless batch.bank_file_at

        send_data OperatorPay::Batches.csv(batch), filename: "#{batch.number}.csv", type: "text/csv"
      end

      private

      def service = OperatorPay::Batches.new(user: current_user)

      def find_batch = @batch ||= OperatorPayBatch.includes(BATCH_INCLUDES).find(params[:id])

      def render_batch(batch, status: :ok)
        render_data OperatorPayBatch.includes(BATCH_INCLUDES).find(batch.id), OperatorPayBatchBlueprint, view: :detail, status:
      end

      def kpis(items)
        ready = items.select(&:ready)
        unpaid = OperatorPayBatch.includes(batch_operators: %i[lines payments]).to_a.select { |b| b.status != "paid" }
        nxt = unpaid.min_by(&:pay_date)
        approver = FinanceApprover.where(company_id: ActsAsTenant.current_tenant.id, can_approve: true)
        { waiting: ready.sum(0.to_d) { |i| i.amount.to_d }, waiting_items: ready.size, waiting_operators: ready.map(&:operator).uniq.size,
          approved_unpaid: unpaid.sum(0.to_d) { |b| b.total - b.paid }, approved_batches: unpaid.size,
          next_pay: nxt && { date: nxt.pay_date, number: nxt.number, amount: nxt.total - nxt.paid, overdue: nxt.pay_date < Date.current },
          can_approve: approver.none? || approver.exists?(user_id: current_user.id) }
      end
    end
  end
end
