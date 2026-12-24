# V8-B7: one line to check the error body of a request spec.
#   expect(json).to have_error_field("stops_attributes[1].name", code: "required")
#   expect(json).to have_error_field("plate", code: "exists", message: /PD997M/)
#   expect(json).to have_error_field("name").first   # it is the first problem: error.message is its message
#   expect(error_fields).to eq([])                     # no field to blame
RSpec::Matchers.define :have_error_field do |field, code: nil, message: nil|
  chain(:first) { @first = true }

  match do |body|
    fields = body.dig(:error, :fields) || []
    row = fields.find { it[:field] == field }
    row && (code.nil? || row[:code] == code) && (message.nil? || values_match?(message, row[:message])) &&
      (!@first || body.dig(:error, :message) == row[:message])
  end

  failure_message do |body|
    "expected error field #{field.inspect}#{" (#{code})" if code}#{' as the first problem' if @first}, " \
      "got message #{body.dig(:error, :message).inspect} and fields #{body.dig(:error, :fields).inspect}"
  end
end

module ErrorFieldHelpers
  def error_fields = json.dig(:error, :fields)
end

RSpec.configure { it.include ErrorFieldHelpers, type: :request }
