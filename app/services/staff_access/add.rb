# Staff Access › Add Domain › Send Confirmation: a new row "sent" and an email with a single-use link to the client's
# contact at that domain. Refused: a personal mail provider, a contact email not at the domain, a domain already on a
# client of the same transport company (unless declined). Other transport companies may hold the same domain.
# Returns [row, token] (the token only for the dev link).
module StaffAccess
  class Add < ApplicationService
    def initialize(client:, params:, actor:)
      @client = client
      @params = params
      @actor = actor
    end

    def call
      StaffAccess.check_allowed!(@client)
      row = ClientEmailDomain.new(company_id: @client.company_id, client: @client, sent_by: @actor, status: "sent",
                                  **@params.to_h.symbolize_keys.slice(:domain, :contact_name, :contact_email))
      token = row.issue_link
      raise Error.for(row) unless row.valid?

      taken!(row.domain) if taken?(row.domain)
      save(row)
      StaffAccessMailer.confirm(row, token).deliver_later
      [ row, token ]
    end

    private

    def taken?(domain) = ClientEmailDomain.where(company_id: @client.company_id, domain:).where.not(status: "declined").exists?

    def taken!(domain) = raise(Error.new("#{domain} is already on a client of yours. Enter a different domain, or remove it from that client first", field_code: "exists", field: :domain, details: { domain: [ "is already on a client of yours" ] }))

    # Two Sends at once: the unique index answers the second.
    def save(row)
      row.save!
    rescue ActiveRecord::RecordNotUnique
      taken!(row.domain)
    end
  end
end
