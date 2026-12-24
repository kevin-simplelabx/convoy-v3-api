# Mobile and Emails, step 2: the code for a mobile / email from step 1 (same kind, tag, value, replace, confirm_token,
# password). Adds it verified, replaces the personal one on Change (the old contact is told: "We told …, in case it was
# not you"), or renews a work email on Verify Again; the first personal email saves the password with it. A mobile on
# another account moves here (numbers get reissued; nothing else comes with it and the old owner is told by email); an
# email on another account is refused (accounts are not joined). A work email (added or verified again) is then matched
# to employers and schools (Links::Match: invitations only).
# Returns { identity, outcome: added | changed | reverified | moved, told (the old contact's display on a change) }.
module ConvoyApp
  module Identities
    class Verify < ApplicationService
      def initialize(account:, code:, **input)
        @account = account
        @code = code
        @input = input
      end

      def call
        ok = Check.call(account: @account, **@input)
        input = ok[:target]
        AppSignInCode.check!(input.value, @code, purpose: :change, account: @account)

        result = AppAccount.transaction do
          @account.lock!
          existing = AppIdentity.lock.find_by(kind: input.kind, value: input.value)
          if existing&.app_account_id == @account.id
            existing.update!(verified_at: Time.current)
            next { identity: existing, outcome: "reverified" }
          end

          outcome = "added"
          if existing
            raise Error.new("This email is on another Convoy account. Sign in with it there instead", code: "on_other_account", field: :value) if existing.email?

            move!(existing)
            outcome = "moved"
          end
          old = ok[:replaces]
          if old
            old.destroy!
            outcome = "changed" if outcome == "added"
          end
          identity = @account.identities.create!(kind: input.kind, tag: ok[:tag], value: input.value, verified_at: Time.current)
          Passwords.save!(@account, ok[:password], nil) if ok[:password]
          { identity:, outcome:, old: }
        end
        Links::Match.call(account: @account) if result[:identity].email? && result[:identity].work?
        old = result.delete(:old)
        tell_old(old, result[:identity]) if old
        result.merge(told: old&.display)
      rescue ActiveRecord::RecordNotUnique
        # Check ran before the lock: the same value / work domain was added by another request just now.
        raise Error.new("This was added just now. Reload Mobile and Emails", code: "changed")
      end

      private

      def move!(existing)
        from = existing.app_account
        existing.destroy!
        AppIdentityMove.create!(kind: existing.kind, value: existing.value, from_app_account: from, to_app_account: @account, moved_at: Time.current)
        email = from.identities.reload.find(&:email?)
        AppMailer.identity_moved(email.value, existing.display).deliver_later if email
      end

      # A Change: the old mobile / email hears about it, in case it was not the person.
      def tell_old(old, identity)
        if old.email?
          AppMailer.email_changed(old.value, identity.display).deliver_later
        else
          Sms.contact_changed(old.value, identity.display)
        end
      end
    end
  end
end
