# The one phone rule (V7-G4): numbers are stored as E.164 ("+6591882045") and shown formatted ("+65 9188 2045"). A number
# typed without a country code belongs to the current company's region (Singapore with no company).
#   normalizes :phone, with: PhoneNormalizer        # fields that validate: keeps only digits and "+" of a bad number, so
#                                                   # the validation message can still show what was typed
#   normalizes :phone, with: PhoneNormalizer::FREE  # free contact fields: a bad number stays as typed (nothing is lost)
#   PhoneNormalizer.display(phone)                  # API, documents and messages
module PhoneNormalizer
  DEFAULT_REGION = "SG".freeze

  module_function

  def default_region = ActsAsTenant.current_tenant&.country.presence || DEFAULT_REGION

  def call(value, region: default_region)
    e164(value, region:) || value.to_s.gsub(/[^\d+]/, "")
  end

  def free(value, region: default_region)
    return if value.blank?

    e164(value, region:) || value.to_s.squish
  end

  def e164(value, region: default_region)
    Phonelib.parse(value, region).then { |p| p.e164 if p.valid? }
  end

  # Only a stored E.164 number is reformatted; anything else is shown as it is.
  def display(value)
    return value unless value.to_s.start_with?("+")

    Phonelib.parse(value).then { |p| p.valid? ? p.international : value }
  end

  FREE = ->(value) { PhoneNormalizer.free(value) }
end
