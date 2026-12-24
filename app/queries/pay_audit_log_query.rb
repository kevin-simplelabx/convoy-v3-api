# HR > Audit Log rows: the current company's audits of pay records, newest first, narrowed by item, action and search,
# all in SQL so every entry can be paged to. The search looks at what is stored: who did it, the record's name, the
# audit's comment and the changed values (not the sentence Pay::AuditLog builds from them).
class PayAuditLogQuery
  # Pay::AuditLog#action_of in SQL.
  ACTION = <<~SQL.squish.freeze
    CASE WHEN audits.auditable_type = 'DriverPayMonth' THEN CASE WHEN audits.action = 'create' THEN 'confirm' ELSE 'reopen' END
         WHEN audits.auditable_type = 'DriverPointLot' AND audits.action = 'create' THEN 'award'
         WHEN audits.auditable_type = 'DriverPointDeduction' AND audits.action = 'create' THEN 'deduct'
         WHEN audits.comment = 'Locked' THEN 'lock'
         WHEN audits.comment = 'Unlocked' THEN 'unlock'
         WHEN audits.action = 'create' THEN 'create'
         WHEN audits.action = 'destroy' THEN 'delete'
         ELSE 'update' END
  SQL
  BY_DRIVER = %w[DriverPayScheme DriverPayRateOverride DriverPayMonth DriverPointLot DriverPointDeduction].freeze

  def initialize(q: nil, action: nil, item: nil)
    @q = q.to_s.strip.presence
    @action = action.presence
    @item = item.presence
  end

  def rows
    types = Pay::AuditLog::ITEMS.select { |_type, item| @item.nil? || item == @item }.keys
    return Audited::Audit.none if types.empty? # an unknown item

    scope = types.map { of_company(it) }.reduce(:or)
    scope = scope.where("#{ACTION} = ?", @action) if @action
    scope = search(scope, types) if @q
    scope.includes(:user).order(created_at: :desc, id: :desc)
  end

  private

  def company = ActsAsTenant.current_tenant

  # The audits table has no company: only audits of the company's records (of the company itself, the pay setting only).
  def of_company(type)
    return Audited::Audit.where(auditable_type: type, auditable_id: company.id, action: "update") if type == "Company"

    Audited::Audit.where(auditable_type: type, auditable_id: type.constantize.unscoped.where(company_id: company.id).select(:id))
  end

  def search(scope, types)
    like = "%#{Audited::Audit.sanitize_sql_like(@q)}%"
    text = Audited::Audit.where(<<~SQL.squish, q: like)
      audits.username ILIKE :q OR audits.comment ILIKE :q
      OR EXISTS (SELECT 1 FROM jsonb_path_query(audits.audited_changes, '$.**') AS changed(value)
                 WHERE jsonb_typeof(changed.value) IN ('string', 'number') AND changed.value #>> '{}' ILIKE :q)
    SQL
    users = User.unscoped.where("COALESCE(NULLIF(users.display_name, ''), users.name) ILIKE ?", like)
    text = text.or(Audited::Audit.where(user_type: "User", user_id: users.select(:id)))
    scope.and(types.reduce(text) { |found, type| found.or(named(type, like)) })
  end

  # Audits of records whose name (reward: title; driver records: the driver) matches.
  def named(type, like)
    records = type.constantize.unscoped
    records = if BY_DRIVER.include?(type) then records.where(driver_id: Driver.unscoped.where("drivers.name ILIKE ?", like).select(:id))
    else records.where(records.klass.arel_table[type == "PayReward" ? :title : :name].matches(like))
    end
    Audited::Audit.where(auditable_type: type, auditable_id: records.select(:id))
  end
end
