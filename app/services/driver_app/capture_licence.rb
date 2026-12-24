# Account › Driving Credentials › Driving Licence / Vocational Licence (capture flow): the driver photographs the card and
# submits it with the expiry date. Physical card = front and back; digital card = one Singpass screenshot (Singapore only).
# Expiry is optional for the driving licence and required for the vocational licence. A new submission replaces the photos
# the companies see; the classes and number already on the licence are kept. The companies get the new list.
module DriverApp
  class CaptureLicence < ApplicationService
    KINDS = %w[dl vl].freeze

    def initialize(account:, params:)
      @account = account
      @params = params.to_h.stringify_keys
    end

    def call
      kind = @params["kind"].to_s
      raise Error.new("Pick the driving or the vocational licence", field_code: "not_in_list", field: :kind, details: { kind: [ "is not dl or vl" ] }) unless KINDS.include?(kind)

      version = @params["card_version"].presence || "physical"
      raise Error.new("Pick physical card or digital licence", field_code: "not_in_list", field: :card_version, details: { card_version: [ "is not physical or digital" ] }) unless DriverLicence::CARD_VERSIONS.include?(version)
      if version == "digital" && @account.country != "SG"
        raise Error.new("The Singpass digital licence is only for Singapore. Photograph the physical card instead", field: :card_version, details: { card_version: [ "is only for Singapore" ] })
      end

      licence = @account.licences.find_or_initialize_by(kind:)
      licence.assign_attributes(card_version: version, captured_at: Time.current)
      attach_photos(licence, version)
      licence.expires_on = @params["expires_on"].presence if @params.key?("expires_on")
      if kind == "vl" && licence.expires_on.blank?
        raise Error.new("Add the expiry date of your vocational licence", field_code: "required", field: :expires_on, details: { expires_on: [ "can't be blank" ] })
      end

      @account.transaction do
        licence.save!
        ShareProfile.call(account: @account.reload)
      end
      licence
    end

    private

    # Physical needs both sides (a new submission replaces both); digital needs one screenshot (no back).
    def attach_photos(licence, version)
      front = @params["card_front"].presence
      back = @params["card_back"].presence
      missing = []
      missing << "card_front" if front.nil?
      missing << "card_back" if version == "physical" && back.nil?
      if missing.any?
        texts = { "card_front" => version == "digital" ? "Add the screenshot of your digital licence" : "Add a photo of the front of your licence",
                  "card_back" => "Add a photo of the back of your licence" }
        raise Error.new(version == "digital" ? texts["card_front"] : "Add the front and the back of your licence", details: missing.index_with { [ "can't be blank" ] },
                        fields: missing.map { { field: it, code: "required", message: texts[it] } })
      end

      licence.card_front = front
      if version == "digital" then licence.remove_card_back!
      else licence.card_back = back
      end
    end
  end
end
