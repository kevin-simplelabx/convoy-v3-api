# Mobile and Emails, step 1: check the mobile / email (Identities::Check) and send its code (purpose change, to the new
# contact). Returns { kind, value, display, tag, replace, expires_in }.
module ConvoyApp
  module Identities
    class SendCode < ApplicationService
      def initialize(account:, ip: nil, **input)
        @account = account
        @input = input
        @ip = ip
      end

      def call
        ok = Check.call(account: @account, **@input)
        AppSignInCode.issue!(ok[:target].value, purpose: :change, account: @account, ip: @ip)
        { **ok[:target].to_h, tag: ok[:tag], replace: ok[:replace], expires_in: AppSignInCode::TTL.to_i }
      end
    end
  end
end
