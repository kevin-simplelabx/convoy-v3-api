# Mobile and Emails › remove (X): never a sign-in contact (the personal mobile and email can only be changed, R8; the last
# identity of a work-only account) and not one in use (Family, invoices, an employer or school link): add another first,
# then switch.
module ConvoyApp
  module Identities
    class Remove < ApplicationService
      def initialize(identity:)
        @identity = identity
      end

      def call
        account = @identity.app_account
        AppAccount.transaction do
          account.lock!
          raise Error.new("This is how you sign in. Add another one first, then switch to it", code: "in_use") if AppIdentity.sign_in?(@identity, account.identities.reload)

          uses = Uses.call(account:)[@identity.id]
          raise Error.new("This is used by #{uses.to_sentence}. Add another one first, then switch to it", code: "in_use") if uses.present?

          @identity.destroy!
          Links::Release.call(identity: @identity)
        end
      end
    end
  end
end
