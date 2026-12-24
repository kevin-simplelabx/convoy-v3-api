# Trip form, "Save to Contacts": the contact typed in one of the pickers becomes a client contact (the trip keeps its own
# text copy). kind: contractor (Main Contractor Contact, a person of the client), requestor or contact (Requestor /
# Point of Contact: a person of the customer when the trip is for one, else of the client). Already saved = no new row.
module Trips
  class SaveContact < ApplicationService
    KINDS = {
      "contractor" => { name: :contractor_contact_name, phone: :contractor_contact_phone, role: "Main contractor contact", customer: false },
      "requestor" => { name: :requestor_name, phone: :requestor_phone, email: :requestor_email, customer: true },
      "contact" => { name: :guest_name, phone: :guest_phone, customer: true }
    }.freeze

    def initialize(trip:, kind:)
      @trip = trip
      @kind = kind.to_s
    end

    def call
      fields = KINDS[@kind] or raise Error.new("Pick which contact to save: #{KINDS.keys.to_sentence(last_word_connector: ' or ')}", field: "save_contact.kind")
      name = @trip.public_send(fields[:name]).presence or raise Error.new("Enter the contact's name before you save it to the client", field_code: "required", field: fields[:name])
      customer = @trip.client_end_customer if fields[:customer]
      contact = ClientContact.new(client: @trip.client, client_end_customer: customer, name:, role: fields[:role],
                                  phone: @trip.public_send(fields[:phone]), email: fields[:email] && @trip.public_send(fields[:email]))
      contact.validate!
      same = ClientContact.kept.where(client_id: @trip.client_id, client_end_customer_id: customer&.id, name: contact.name, phone: contact.phone)
      same.first || contact.tap(&:save!)
    end
  end
end
