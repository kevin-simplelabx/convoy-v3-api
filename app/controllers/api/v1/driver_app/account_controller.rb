# Account Security › Delete Account: a code to the mobile, then the account is scheduled for deletion (30 days; signing in
# before cancels it). Every phone is signed out, so the answer is the last one this phone gets.
# Configurations › Time Format is saved here too (V9-A1), for the texts the server writes to the driver.
module Api
  module V1
    module DriverApp
      class AccountController < BaseController
        # PATCH /driver/account { account: { time_format (12|24) } } → the account (as in the session)
        def update
          current_account.update!(params.expect(account: [ :time_format ]))
          render_data(current_account.decorate, DriverAccountBlueprint)
        end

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
