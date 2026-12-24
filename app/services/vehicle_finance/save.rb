# Vehicle Financials > edit form (Save): funding, purchase, loan terms, the lender's schedule file (or the document read
# of it: empty fields are filled from the reading and the instalments it shows as paid are marked). A schedule for
# another plate needs use_anyway. remove_schedule_file drops the file.
module VehicleFinance
  class Save < ApplicationService
    FLAGS = %i[remove_schedule_file].freeze
    FIELDS = %i[funding purchase_price down_payment bought_on lender account_number loan_amount rate tenure_months term_charge
                first_instalment monthly_instalment last_instalment first_due_on].freeze

    def initialize(vehicle:, params:, user:, document_read: nil, use_anyway: false)
      @vehicle = vehicle
      @params = params
      @user = user
      @read = document_read
      @use_anyway = use_anyway
    end

    def call
      raise Error.new("#{@vehicle.plate} is not an own vehicle, so it has no Vehicle Financials. Only own vehicles have a purchase or loan", code: "not_own") unless @vehicle.own?
      raise Error.new("#{@vehicle.plate} is a rental bus, so it has no purchase or loan. Enter its rent on the Rental line instead", code: "rented") if @vehicle.rented?

      fin = @vehicle.financial || @vehicle.build_financial(company_id: @vehicle.company_id)
      VehicleFinancial.transaction do
        fin.assign_attributes(@params.slice(*FIELDS, :schedule_file).merge(updated_by: @user))
        remove_file(fin) if ActiveModel::Type::Boolean.new.cast(@params[:remove_schedule_file]) && @read.nil?
        paid = apply_reading(fin) if @read
        fin.save!
        mark_paid(fin, paid) if paid
      end
      fin
    end

    private

    def apply_reading(fin)
      raise Error.new("That file was read as a #{@read.kind.humanize.downcase}, not a loan schedule. Upload the loan schedule again", field: :document_read_id) unless @read.kind == "vehicle_loan_schedule"
      raise Error.new("The loan schedule could not be read. Remove the file and upload another one, or type the loan in", code: "read_failed", field: :document_read_id) if @read.failed?
      raise Error.new("The loan schedule is still being read. Wait a moment, then save again", code: "still_reading", field: :document_read_id) unless @read.done?

      r = (@read.result || {}).deep_symbolize_keys
      if r[:plate].present? && r[:plate] != @vehicle.plate.delete(" ") && !@use_anyway
        raise Error.new("This schedule is for #{r[:plate]}, not #{@vehicle.plate}. Use it anyway, or remove the file and upload the right one", code: "plate_mismatch", field: :document_read_id)
      end

      FIELDS.each { |k| fin[k] = r[k] if fin[k].blank? && r[k].present? }
      fin.funding = "loan"
      fin.document_read = @read
      fin.schedule_file = @read.file.file if fin.schedule_file.blank? && @read.file.present?
      Array(r[:paid])
    end

    # Remove File: the schedule file and the reading it came from (instalments already marked paid stay).
    def remove_file(fin)
      fin.remove_schedule_file!
      fin.document_read = nil
    end

    def mark_paid(fin, paid)
      paid.each do |p|
        fin.payments.find_or_create_by!(instalment_no: p[:n]) { |x| x.assign_attributes(paid_on: p[:paid_on] || Date.current, recorded_by: @user) }
      end
    end
  end
end
