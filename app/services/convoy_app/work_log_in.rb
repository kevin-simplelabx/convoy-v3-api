# Log In, Work tab: a code to the work email each time, never a password. The only log-in that creates an account: a
# work email no account has makes one (tag work, Create Your Account next). A personal provider (or an email someone has
# as their personal email) answers personal_email ("Use the Email tab"). An existing account goes through Admit (the
# new-phone code to its mobile, else its personal email).
# A new account (A5, Q11): shuttles of clients whose Staff Access domain is Live link at once (no Accept card) and the
# answer carries work_link { linked, message, name_guess } for Your Name and the flash; nothing Live → the Request Access
# card on Home (ConvoyApp::RequestAccess). Only here: a work email added in Mobile and Emails keeps Accept / Not Me.
module ConvoyApp
  module WorkLogIn
    module_function

    PERSONAL = "This looks like a personal email. Log in with the Email tab, or enter your work email.".freeze

    # Step 1. Returns { kind, value, display, expires_in }.
    def send_code(email:, ip: nil)
      target = check!(email)
      AppSignInCode.issue!(target.value, purpose: :work, ip:)
      { **target.to_h, expires_in: AppSignInCode::TTL.to_i }
    end

    # Step 2. Returns { signed_in: [token, jwt], work_link: (new account only) } or { new_device: answer }.
    def sign_in(email:, code:, device:, ip: nil)
      target = check!(email)
      AppSignInCode.check!(target.value, code, purpose: :work)
      identity = AppIdentity.find_by(kind: "email", value: target.value)
      return Admit.call(account: identity.app_account, method: :code, via: "work", device:, ip:) if identity

      account, created = create_account(target)
      return Admit.call(account:, method: :code, via: "work", device:, ip:) unless created

      linked = Links::Match.call(account:, direct: true)
      { signed_in: IssueToken.call(account:, method: :code, device:), work_link: work_link(target, linked) }
    end

    # "Google Asia Pacific added you. Its shuttle is on Home"; Your Name filled in from the email only when linked (HTML).
    def work_link(target, linked)
      return { linked: [], message: nil, name_guess: nil } if linked.empty?

      { linked:, message: "#{linked.map { it[:organisation] }.uniq.to_sentence} added you. Its shuttle is on Home", name_guess: name_guess(target.value) }
    end

    # rachel.tan@google.com → Rachel / Tan; mary.ann.lee@ → Mary Ann / Lee; one word → first only.
    def name_guess(email)
      words = email.split("@").first.split(/[._-]+/).compact_blank.map(&:capitalize)
      return nil if words.empty? || words.any? { it.match?(/\d/) }

      words.size > 1 ? { first_name: words[0..-2].join(" "), last_name: words.last } : { first_name: words.first, last_name: nil }
    end

    def check!(email)
      target = Target.call(kind: "email", value: email)
      personal = ConvoyApp.free_mail?(target.domain) || AppIdentity.exists?(kind: "email", value: target.value, tag: "personal")
      raise ApplicationService::Error.new(PERSONAL, code: "personal_email", field: :email, details: { email: [ "is a personal email" ] }) if personal

      target
    end

    # Two phones creating the same account at once: the second finds the first one's account (and is admitted as a log-in).
    # Returns [account, created].
    def create_account(target)
      AppAccount.transaction(requires_new: true) do
        account = AppAccount.create!(joined_via: "work")
        account.identities.create!(kind: "email", tag: "work", value: target.value, verified_at: Time.current)
        [ account, true ]
      end
    rescue ActiveRecord::RecordNotUnique
      [ AppIdentity.find_by!(kind: "email", value: target.value).app_account, false ]
    end
  end
end
