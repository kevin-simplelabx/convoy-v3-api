# Finance > Finance Settings: Save / Save & Lock (rules of the prototype). approvers: the whole list
# [{ user_id, can_prepare, can_approve }].
module Finance
  class SaveSettings < ApplicationService
    FIELDS = %i[gst_on gst_rate gst_mode gst_reg_no approval brand_name brand_uen brand_address brand_phone brand_email brand_note
                bank_id account_number account_name paynow payment_note
                booking_card_on booking_card_fee_pct booking_paynow_on] + FinanceSetting::DOC_TYPES.keys.map { |t| :"prefix_#{t}" }

    def initialize(settings:, params:, user:, lock: false)
      @s = settings
      @params = params
      @user = user
      @lock = lock
    end

    def call
      raise Error.new("Finance Settings are locked. Unlock them first, then save your changes", code: "locked") if @s.locked?

      FinanceSetting.transaction do
        @s.assign_attributes(@params.slice(*FIELDS))
        rows = approver_rows
        check!(rows)
        @s.save!
        save_approvers(rows) if rows
        @s.update!(locked_at: Time.current, locked_by: @user) if @lock
      end
      @s
    end

    private

    def approver_rows
      return nil unless @params.key?(:approvers)

      Array(@params[:approvers]).map { |r| r.to_h.symbolize_keys }.map do |r|
        { user_id: r[:user_id].to_i, can_prepare: bool(r[:can_prepare], true), can_approve: bool(r[:can_approve], false) }
      end.uniq { |r| r[:user_id] }
    end

    def check!(rows)
      raise Error.new("Enter a GST rate above 0 and below 100, for example 9. GST is on, so it needs a rate", field: :gst_rate) if @s.gst_on? && !(@s.gst_rate.to_d.positive? && @s.gst_rate < 100)

      prefixes = FinanceSetting::DOC_TYPES.keys.map { |t| @s.prefix(t) }
      blank = FinanceSetting::DOC_TYPES.keys.find { |t| @s.prefix(t).blank? }
      raise Error.new("Enter a prefix for #{blank.to_s.humanize.downcase} numbers, for example INV. Every document type needs one", field_code: "required", field: "prefix_#{blank}") if blank
      same = FinanceSetting::DOC_TYPES.keys.select { |t| prefixes.count(@s.prefix(t)) > 1 }
      if same.any?
        message = "#{@s.prefix(same.first)} is the prefix of more than one document type. Give each document type its own prefix"
        raise Error.new(message, fields: same.map { { field: "prefix_#{it}", code: "exists", message: } })
      end
      raise Error.new("Enter the account number for the bank you picked", field_code: "required", field: :account_number) if @s.bank_id && @s.account_number.blank?

      rows ||= @s.approvers.map { |a| { user_id: a.user_id, can_prepare: a.can_prepare, can_approve: a.can_approve } }
      users = User.kept.active.where(company_id: @s.company_id)
      raise Error.new("Some of the approvers are not active users of this company. Remove them from the list, or add them as users first", field: :approvers) if users.where(id: rows.pluck(:user_id)).count != rows.size

      approvers = rows.select { |r| r[:can_approve] }
      raise Error.new("Add at least one approver, someone who can approve operator pay runs", field_code: "required", field: :approvers) if approvers.empty?
      return unless @s.approval_maker?

      raise Error.new("Maker-checker needs at least two active users, and this company has #{users.count}. Add another user in Settings > Users first", field: :approval) if users.count < 2
      return if approvers.size >= 2 || rows.any? { |r| r[:can_prepare] && !r[:can_approve] }

      raise Error.new("Maker-checker needs two different people: one who prepares and one who approves. Add a second approver or a preparer", field: :approvers)
    end

    def save_approvers(rows)
      FinanceApprover.where(company_id: @s.company_id).where.not(user_id: rows.pluck(:user_id)).destroy_all
      rows.each do |r|
        FinanceApprover.find_or_initialize_by(company_id: @s.company_id, user_id: r[:user_id]).update!(r.slice(:can_prepare, :can_approve))
      end
    end

    def bool(value, default) = value.nil? ? default : ActiveModel::Type::Boolean.new.cast(value)
  end
end
