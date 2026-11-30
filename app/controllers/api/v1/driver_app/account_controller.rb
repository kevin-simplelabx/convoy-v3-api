# Account Security › Delete Account: a code to the mobile, then the account is scheduled for deletion (30 days; signing in
# before cancels it). Every phone is signed out, so the answer is the last one this phone gets.
module Api
  module V1
    module DriverApp
      class AccountController < BaseController
        # POST /driver/account/code → { phone_display, expires_in } (SMS code to the account's mobile)
        def code
          render json: { data: ::DriverApp::DeleteAccount.send_code(account: current_account, ip: request.remote_ip) }
        end

        # DELETE /driver/account { code } → { deletion_requested_at, delete_on }
        def destroy
          account = ::DriverApp::DeleteAccount.schedule(account: current_account, code: params.require(:code))
          render json: { data: { deletion_requested_at: account.deletion_requested_at, delete_on: account.deletion_on } }
        end
      end
    end
  end
end
