# Service objects: ExampleService.call(...) runs #call on a new instance.
class ApplicationService
  def self.call(...) = new(...).call

  # Raised for a business rule the user can fix; rendered as 422 with the message (code "invalid" unless given, and
  # details when the screen needs more, such as what a confirmation should list).
  # V8-B7: name the field to blame so the FE can mark it: field: "start_time" (the error's own code and message), or
  # fields: [{ field:, code:, message: }] for several. Error.for(record) raises a model's errors in the same shape.
  # field_code: the code of the field row only (required, exists, not_in_list...), so the top-level code stays "invalid".
  class Error < StandardError
    attr_reader :code, :details, :fields

    def initialize(message = nil, code: nil, details: nil, field: nil, fields: nil, field_code: nil)
      super(message)
      @code = code
      @details = details
      @fields = fields&.map { it.to_h.symbolize_keys.slice(:field, :code, :message) } ||
                (field ? [ { field: field.to_s, code: field_code || code || "invalid", message: } ] : [])
    end

    # The record's errors as a service error (ApiError.invalid). prefix: where the record sits in the params ("return_trip").
    def self.for(record, prefix: nil, code: nil)
      error = ApiError.invalid(record, prefix:, code:)
      new(error[:message], **error.except(:message))
    end
  end

  # The same, refused as 403 (the person may not do this at all, e.g. a suspended Driver account signing in).
  class Forbidden < Error; end
  # 409: the record moved on since the caller last saw it (e.g. a route plan step that is no longer the latest, V8-F1).
  class Conflict < Error; end
end
