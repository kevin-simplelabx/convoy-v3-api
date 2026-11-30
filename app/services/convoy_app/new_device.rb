# New Phone: logging in on a phone the account has not used before sends a second code to the account's other
# **personal** contact (mobile log-in → the personal email; email log-in → the mobile; Work tab → the mobile, else the
# personal email). An account with one contact, or only work emails, gets no second code. The answer carries a pending
# token (signed, 10 minutes, this account and phone only, void once the password or the contacts change) that the app
# sends back with the code (finish) or to ask for a new code (resend). The contact is masked: the person has not proved
# who they are yet.
module ConvoyApp
  module NewDevice
    module_function

    TTL = AppSignInCode::TTL

    def verifier = Rails.application.message_verifier(:app_new_device)

    # The identity that gets the second code, or nil (no check).
    def contact(account, via)
      personal = account.identities.select(&:personal?)
      case via.to_s
      when "mobile" then personal.find(&:email?)
      when "email" then personal.find(&:mobile?)
      else personal.find(&:mobile?) || personal.find(&:email?)
      end
    end

    # Sends the code. Returns { next, sent_to { kind, display }, pending_token, expires_in }.
    def start(account:, method:, contact:, device:, ip: nil)
      token = verifier.generate({ "a" => account.id, "m" => method.to_s, "t" => contact.id, "d" => device.to_h, "fp" => fingerprint(account) },
                                expires_in: TTL)
      answer(account, contact, token, ip)
    end

    # A new code for a pending token (older codes stop working).
    def resend(token:, ip: nil)
      account, _method, contact, = read!(token)
      answer(account, contact, token, ip)
    end

    # The second code: signs in (the phone is now known). Returns [token, jwt].
    def finish(token:, code:)
      account, method, contact, device = read!(token)
      AppSignInCode.check!(contact.value, code, purpose: :new_device, account:)
      IssueToken.call(account:, method:, device:)
    end

    def answer(account, contact, token, ip)
      AppSignInCode.issue!(contact.value, purpose: :new_device, account:, ip:)
      { next: "new_device", sent_to: { kind: contact.kind, display: ConvoyApp.masked(contact) }, pending_token: token,
        expires_in: TTL.to_i }
    end

    def read!(token)
      data = verifier.verified(token.to_s)
      account = data && AppAccount.find_by(id: data["a"])
      contact = account&.identities&.find { it.id == data["t"] }
      unless contact && ActiveSupport::SecurityUtils.secure_compare(data["fp"].to_s, fingerprint(account))
        raise ApplicationService::Error.new("This log-in has expired. Log in again", code: "sign_in_expired")
      end

      [ account, data["m"], contact, Device.from_h(data["d"]) ]
    end

    # Changes with the password and the contacts, so older pending tokens stop working.
    def fingerprint(account)
      Digest::SHA256.hexdigest([ account.id, account.encrypted_password, *account.identities.map(&:value).sort ].join(":"))[0, 16]
    end
  end
end
