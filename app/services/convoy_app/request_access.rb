# Convoy App › Home › Request Access (accounts made on the Work tab with no shuttle linked): "Nothing is linked to <email>
# yet… Ask for access and we pass it on." Routed (R9) to every transport company with a client on the email's domain
# (a Staff Access row not declined, kept company client, active company), else to Convoy as a Company Lead. The answer is
# the same either way, so it never shows which companies use Convoy. Once per account.
module ConvoyApp
  class RequestAccess < ApplicationService
    def initialize(account:, company_name:, message: nil)
      @account = account
      @company_name = company_name
      @message = message
    end

    # The Home card (nil when hidden): { email, company_guess, company_name, access_requested_at }.
    def self.card(account, employers)
      return nil unless account.joined_via == "work" && employers.empty?

      identity = work_identity(account) or return nil
      last = AccessRequest.where(app_account_id: account.id).order(:created_at).last
      { email: identity.value, company_guess: company_guess(identity.domain), company_name: last&.company_name, access_requested_at: last&.created_at }
    end

    # The work email the account was made with (the first one).
    def self.work_identity(account) = account.identities.select { it.email? && it.work? }.min_by(&:id)

    # google.com → Google; mapletree-investments.com.sg → Mapletree Investments (HTML coGuess).
    def self.company_guess(domain) = domain.to_s.split(".").first.to_s.tr("-_", "  ").squish.gsub(/\b\w/, &:upcase)

    def call
      identity = self.class.work_identity(@account)
      raise Error.new("Request Access is for accounts made with a work email", code: "work_email_needed") unless @account.joined_via == "work" && identity
      raise Error.new("Your company’s shuttle is already linked", code: "already_linked") if Shuttles.employers(@account).any?
      raise Error.new("Enter your company", field_code: "required", field: :company_name, details: { company_name: [ "can't be blank" ] }) if @company_name.to_s.squish.blank?
      raise Error.new("Keep the message under 500 characters", field: :message, details: { message: [ "is too long" ] }) if @message.to_s.strip.size > 500

      @account.with_lock do
        if (last = AccessRequest.where(app_account_id: @account.id).order(:created_at).last)
          raise Error.new("Access already requested on #{last.created_at.to_date.strftime('%-d %b %Y')}", code: "exists")
        end

        AccessRequest.transaction { route(identity).map { |attrs| AccessRequest.create!(**base(identity), **attrs) } }.first
      end
    end

    private

    def base(identity)
      { app_account: @account, email: identity.value, domain: identity.domain, company_name: @company_name, message: @message,
        name: @account.display_name }
    end

    # One row per transport company with a client on the domain; none → one row with a new Company Lead.
    def route(identity)
      clients = ActsAsTenant.without_tenant do
        ClientEmailDomain.where(domain: identity.domain).where.not(status: "declined")
                         .where(client_id: Client.kept.managed.company.select(:id), company_id: Company.active.select(:id))
                         .order(:id).pluck(:company_id, :client_id).uniq(&:first)
      end
      return clients.map { |company_id, client_id| { company_id:, client_id: } } if clients.any?

      lead = CompanyLead.create!(domain: identity.domain, company_name: @company_name.to_s.squish.truncate(120), message: @message.to_s.strip.presence,
                                 named_name: @account.display_name, named_via: identity.value, source: "Convoy app, Request Access", asked_at: Time.current)
      [ { company_lead_id: lead.id } ]
    end
  end
end
