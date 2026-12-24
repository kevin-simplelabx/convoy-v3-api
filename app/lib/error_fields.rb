# V8-B7: turns model errors into the `fields` list of an error response: [{ field:, code:, message: }].
# - field = the param path the FE sent: "name", "client_id" (a belongs_to is named by its key),
#   "stops_attributes[1].scheduled_time" (nested attributes need index_errors: :nested_attributes_order), with an optional
#   prefix ("return_trip.start_time"). Errors on :base have no field and are not listed (ErrorFields.message uses them).
# - code = our name for the Rails error type (blank → required, taken → exists...); a named type added by a model
#   (errors.add(:x, :stop_time_order, message: "...")) keeps its own name; a plain text message is "invalid".
# - message = a whole sentence for the user: the model's own text when it wrote one (a text that starts with a capital is
#   used as it is), otherwise the en.yml template errors.fields.<code> with the field's name and value.
module ErrorFields
  module_function

  CODES = { blank: "required", empty: "required", required: "required", taken: "exists", present: "must_be_empty",
            inclusion: "not_in_list", exclusion: "reserved", confirmation: "does_not_match", accepted: "must_accept",
            in: "out_of_range" }.freeze
  # Rails types we have a template for (en.yml errors.fields.*); any other type is a rule of ours.
  RAILS_TYPES = %i[blank empty required taken present inclusion exclusion confirmation accepted in invalid too_long too_short
                   wrong_length not_a_number not_an_integer greater_than greater_than_or_equal_to less_than
                   less_than_or_equal_to equal_to other_than odd even].freeze

  def from(errors, prefix: nil)
    errors = errors.errors if errors.respond_to?(:errors)
    errors.reject { it.attribute == :base }.map { field(it, prefix) }
  end

  # The first problem, the way the FE shows it (one at a time): the first error in the order the model's validations
  # added it, which follows the form from the top. A rule on the whole record (base) counts too.
  def message(errors)
    errors = errors.errors if errors.respond_to?(:errors)
    errors.first && sentence(errors.first)
  end

  def field(error, prefix = nil)
    { field: [ prefix.presence, path(error) ].compact.join("."), code: code(error), message: sentence(error) }
  end

  def code(error)
    type = error.type
    return "invalid" unless type.is_a?(Symbol)

    CODES[type] || type.to_s
  end

  def sentence(error)
    return error.message if error.attribute == :base

    own = own_text(error)
    return own if own

    text = I18n.t("errors.fields.#{template(error)}", **interpolation(error), default: "").presence
    text ? text.upcase_first : error.full_message
  end

  # "stops[1].scheduled_time" → "stops_attributes[1].scheduled_time"; "client" → "client_id".
  def path(error)
    klass = error.base.class
    *parents, last = error.attribute.to_s.split(".")
    parts = parents.map do |part|
      name, index = part.match(/\A(\w+)(\[\d+\])?\z/)&.captures
      reflection = name && klass.try(:reflect_on_association, name.to_sym)
      next part unless reflection

      nested = klass.nested_attributes_options.key?(name.to_sym)
      klass = reflection.klass
      "#{name}#{'_attributes' if nested}#{index}"
    end
    reflection = klass.try(:reflect_on_association, last.to_sym)
    parts << if reflection&.belongs_to? then reflection.foreign_key.to_s
    elsif reflection && klass.nested_attributes_options.key?(last.to_sym) then "#{last}_attributes"
    else last
    end
    parts.pop if last == "base" # a whole nested row ("runs_attributes[0]")
    parts.join(".")
  end

  # A model's own wording: errors.add(:name, "Enter a name") or errors.add(:x, :code, message: "...").
  def own_text(error)
    raw = error.options[:message] || (error.type unless error.type.is_a?(Symbol))
    return if raw.nil? || raw.is_a?(Symbol) # a Symbol is a Rails default key (belongs_to: message: :required)

    # error.message fills %{value}; a text is a fragment ("is already...") only when it starts in lower case.
    text = error.message
    text.match?(/\A[^[:lower:]]/) || raw.to_s.start_with?("%{value}") ? text : error.full_message
  end

  def template(error)
    type = error.type
    return "invalid" unless RAILS_TYPES.include?(type)
    return "required_pick" if CODES[type] == "required" && association?(error)

    (CODES[type] || type).to_s
  end

  def interpolation(error)
    inner = inner(error)
    attribute = inner.attribute.to_s
    value = error.options.key?(:value) ? error.options[:value] : inner.base.try(:read_attribute, attribute)
    model = inner.base.class.model_name.human.downcase_first
    name = inner.base.class.human_attribute_name(attribute).downcase_first
    name = "#{model} #{name}" if !inner.equal?(error) && !name.start_with?(model) # a nested row says whose field: "stop name"
    { attribute: name, model:, value: value.presence&.to_s || I18n.t("errors.fields.this_value"), count: error.options[:count] }
  end

  def association?(error)
    inner = inner(error)
    inner.base.class.try(:reflect_on_association, inner.attribute)&.belongs_to?
  end

  # A nested error (stops[1].name) wraps the child's own error, which knows the child model and its attribute.
  def inner(error) = error.respond_to?(:inner_error) ? inner(error.inner_error) : error
end
