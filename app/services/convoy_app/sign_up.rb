# Create Account, steps 1–2: a mobile or a personal email, then its code makes the account (Your Name is step 3:
# PATCH /app/profile; step 4 adds the other contact and the password through Mobile and Emails / Password). An email here
# is always personal, even at a company domain ("Personal Email", R2); work emails use the Work tab. A mobile or email
# an account already has answers account_exists ("Log In Instead"), except an account that never finished Create Your
# Account: its code carries on with it.
module ConvoyApp
  module SignUp
    module_function

    # Step 1. Returns { kind, value, display, expires_in }.
    def send_code(mobile: nil, email: nil, ip: nil)
      target = check!(mobile:, email:)
      AppSignInCode.issue!(target.value, purpose: :sign_up, ip:)
      { **target.to_h, expires_in: AppSignInCode::TTL.to_i }
    end

    # Step 2. Returns [token, jwt] of the new (or unfinished) account.
    def create(code:, device:, mobile: nil, email: nil)
      target = check!(mobile:, email:)
      AppSignInCode.check!(target.value, code, purpose: :sign_up)
      account = AppIdentity.find_by(kind: target.kind, value: target.value)&.app_account || create_account(target)
      IssueToken.call(account:, method: :code, device:)
    end

    def check!(mobile:, email:)
      target = Target.call(mobile:, email:)
      account = AppIdentity.find_by(kind: target.kind, value: target.value)&.app_account
      if account&.profile_complete?
        raise ApplicationService::Error.new("There is already an account with #{target.display}. Log in instead", code: "account_exists", field: target.kind)
      end

      target
    end

    # Two phones signing up with the same value at once: the second finds the first one's account.
    def create_account(target)
      AppAccount.transaction(requires_new: true) do
        account = AppAccount.create!(joined_via: target.kind == "mobile" ? "mobile" : "email")
        account.identities.create!(kind: target.kind, tag: "personal", value: target.value, verified_at: Time.current)
        account
      end
    rescue ActiveRecord::RecordNotUnique
      AppIdentity.find_by!(kind: target.kind, value: target.value).app_account
    end
  end
end
