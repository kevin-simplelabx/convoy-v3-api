# V8-B7: the one error body of the API, { error: { code, message, details, fields } }. Built here only, so the controllers
# (ErrorHandling), rack-attack and service errors cannot drift apart. Pure functions: no request, no I18n state kept.
# - fields: [{ field, code, message }] (ErrorFields), [] when no field is to blame.
# - details: optional, kept as before (field => [full messages], or what a screen needs, e.g. retry_after).
module ApiError
  module_function

  def body(code:, message:, details: nil, fields: nil)
    { error: { code: code.to_s, message:, details:, fields: fields || [] }.compact }
  end

  # A model that failed validation: message = its first problem, fields = one row per field, details as before.
  def invalid(record, prefix: nil, code: nil)
    { code: code || "invalid", message: ErrorFields.message(record) || "Invalid", details: details(record),
      fields: ErrorFields.from(record, prefix:) }
  end

  # field => [full messages]. A model's own sentence stays as it is (no "Name " put in front of it).
  def details(record)
    record.errors.group_by_attribute.transform_values { |list| list.map { ErrorFields.own_text(it) || it.full_message } }
  end
end
