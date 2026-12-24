# Account Security › Mobile Number. Mobile numbers can be recycled, so the driver needs a verified email first. Three steps:
#   send_email_code → a code to the email; start(code, phone) → the email code is checked, a code goes to the new number
#   and a change token (30 minutes) proves the email step; finish(token, code) → the number changes.
# The companies the driver works for (pending and active records) see the new number. Other phones stay signed in. Past
# companies keep the number they had.
module DriverApp
  module ChangeMobile
    module_function

    def verifier = Rails.application.message_verifier(:driver_change_mobile)

    # Step 1: the email code. Answer { email_masked, expires_in }.
    def send_email_code(account:, ip: nil)
      raise ApplicationService::Error.new("Add your email first. A mobile number can only be changed with a verified email", code: "email_needed") if account.email.blank?
      raise ApplicationService::Error.new("Verify your email first. A mobile number can only be changed with a verified email", code: "email_unverified") unless account.email_verified?

      _record, code = DriverCode.issue!(purpose: :change_mobile_email, target: account.email, account:, ip:)
      DriverMailer.code(account.email, code, "change_mobile_email").deliver_later
      { email_masked: account.email_masked, expires_in: DriverCode::TTL.to_i, **DriverApp.dev_code(code) }
    end

    # Step 2: the email code and the new number (with "+"). Answer { change_token, phone, phone_display, expires_in }.
    def start(account:, code:, phone:, ip: nil)
      phone = new_number!(account, phone)
      DriverCode.verify!(purpose: :change_mobile_email, target: account.email.to_s, code:)
      answer(account, phone, ip)
    end

    # A new code to the new number for a change token (older codes stop working).
    def resend(account:, token:, ip: nil)
      answer(account, read!(account, token), ip, token:)
    end

    # Step 3: the code from the new number. Returns the account.
    def finish(account:, token:, code:)
      phone = read!(account, token)
      DriverCode.verify!(purpose: :change_mobile, target: phone, code:)
      account.transaction do
        check_free!(account, phone)
        account.update!(phone:, phone_verified_at: Time.current)
        follow_companies(account, phone)
        ShareProfile.call(account:)
      end
      account
    rescue ActiveRecord::RecordNotUnique
      raise ApplicationService::Error.new("#{Phonelib.parse(phone).international} is already used for another Driver account. Enter a different number", code: "exists",
                                          field: :phone, details: { phone: [ "is already used" ] })
    end

    def answer(account, phone, ip, token: nil)
      _record, code = DriverCode.issue!(purpose: :change_mobile, target: phone, account:, ip:)
      token ||= verifier.generate({ "a" => account.id, "p" => phone, "fp" => fingerprint(account) }, expires_in: DriverCode::TTL)
      { change_token: token, phone:, phone_display: Phonelib.parse(phone).international, expires_in: DriverCode::TTL.to_i,
        **DriverApp.dev_code(code) }
    end

    # The new number in E.164: it must differ from the current one and no other account may have it, nor a company a
    # driver works for another driver with it.
    def new_number!(account, value)
      phone = DriverApp.phone!(value)
      if phone == account.phone
        raise ApplicationService::Error.new("#{Phonelib.parse(phone).international} is already your number. Enter a new one", field: :phone, details: { phone: [ "is the same as now" ] })
      end

      check_free!(account, phone)
      phone
    end

    def check_free!(account, phone)
      if DriverAccount.where(phone:).where.not(id: account.id).exists?
        raise ApplicationService::Error.new("#{Phonelib.parse(phone).international} is already used for another Driver account. Enter a different number", code: "exists",
                                            field: :phone, details: { phone: [ "is already used" ] })
      end

      clash = live_records(account).find { |m| m.class.live.where(company_id: m.company_id, phone:).where.not(id: m.id).exists? }
      return unless clash

      raise ApplicationService::Error.new("#{clash.company.name} already has another driver with that number. Ask them to change it first",
                                          field_code: "exists", field: :phone, details: { phone: [ "is used by another driver of #{clash.company.name}" ] })
    end

    def live_records(account) = ActsAsTenant.without_tenant { account.memberships.select { it.pending? || it.active? } }

    # Each company's record (invitation or driver) takes the new number.
    def follow_companies(account, phone)
      live_records(account).each do |member|
        ActsAsTenant.with_tenant(member.company) do
          member.phone_changed_by_driver = true
          member.update!(phone:)
        end
      end
    end

    def read!(account, token)
      data = verifier.verified(token.to_s)
      unless data && data["a"] == account.id && ActiveSupport::SecurityUtils.secure_compare(data["fp"].to_s, fingerprint(account))
        raise ApplicationService::Error.new("This number change has expired. Start the change again", code: "change_expired")
      end

      data["p"]
    end

    # Changes with the number, so a change token works once.
    def fingerprint(account) = Digest::SHA256.hexdigest("#{account.id}:#{account.phone}")[0, 16]
  end
end
