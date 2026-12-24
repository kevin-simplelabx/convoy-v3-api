# Whether a mobile / email may be added to an account (Mobile and Emails, Create Account step 4), before its code is sent
# and again when the code comes back. Mobiles are personal; one mobile and one personal email (else Change, replace:
# true); a work email per domain and never a personal provider; not one already on the account, except a work email being
# verified again.
# - Change (replace a personal one): "Confirm it is you" first (confirm_token, Confirm); Change Mobile needs a personal
#   email on the account (email_needed), so the person can still log in while the number changes.
# - The first personal email of an account with no password also sets the password (password, password_confirmation).
# Returns { target, tag, replace, reverify, replaces (the personal identity it replaces), password (to save) }.
module ConvoyApp
  module Identities
    class Check < ApplicationService
      def initialize(account:, kind:, value:, tag: nil, replace: false, confirm_token: nil, password: nil, password_confirmation: nil)
        @account = account
        @target = Target.call(kind:, value:)
        @tag = @target.kind == "mobile" ? "personal" : tag.to_s.presence || "personal"
        @replace = ActiveModel::Type::Boolean.new.cast(replace) || false
        @confirm_token = confirm_token
        @password = password
        @password_confirmation = password_confirmation
      end

      def call
        raise Error.new("Choose personal or work", field_code: "not_in_list", field: :tag, details: { tag: [ "is not valid" ] }) unless %w[personal work].include?(@tag)

        mine = @account.identities.find { it.kind == @target.kind && it.value == @target.value }
        reverify = mine&.work? && @tag == "work"
        replaces = nil
        unless reverify
          raise Error.new("This is already on your account", field_code: "exists", field: :value) if mine

          @tag == "work" ? check_work! : replaces = check_personal!
        end
        { target: @target, tag: @tag, replace: @replace, reverify: !!reverify, replaces:, password: password! }
      end

      private

      def check_work!
        if ConvoyApp.free_mail?(@target.domain)
          raise Error.new("Gmail, Outlook and other personal providers can't be a work email. Add it as your personal email instead",
                          code: "not_work_email", field: :value, details: { value: [ "is a personal provider" ] })
        end
        raise Error.new("You already have a work email at #{@target.domain}. Remove it first to add another", field_code: "exists", field: :value) if @account.work_emails.any? { it.domain == @target.domain }
      end

      # The personal identity a Change replaces (confirmed first), or nil for an Add.
      def check_personal!
        old = @account.identities.find { it.kind == @target.kind && it.personal? }
        return unless old
        unless @replace
          raise Error.new(@target.kind == "mobile" ? "You can only have one mobile number. Use Change Mobile" : "You can only have one personal email. Use Change Personal Email",
                          field_code: "exists", field: :value)
        end
        if old.mobile? && @account.personal_email.nil?
          raise Error.new("Add a personal email first, so you can still log in while you change your number", code: "email_needed", field: :value)
        end

        Confirm.check!(account: @account, identity: old, token: @confirm_token)
        old
      end

      # The password to save with the first personal email of an account without one; nil otherwise.
      def password!
        return unless @target.kind == "email" && @tag == "personal" && !@account.password_set? && @account.personal_email.nil?

        Passwords.check!(@password, @password_confirmation)
        @password
      end
    end
  end
end
