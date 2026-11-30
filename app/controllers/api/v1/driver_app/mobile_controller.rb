# Account Security › Mobile Number: code to the email → the new number → code to the new number. Other phones stay signed in.
module Api
  module V1
    module DriverApp
      class MobileController < BaseController
        # POST /driver/mobile/code → { email_masked, expires_in } (422 email_needed "Add an email first" / email_unverified)
        def code
          render json: { data: ::DriverApp::ChangeMobile.send_email_code(account: current_account, ip: request.remote_ip) }
        end

        # POST /driver/mobile/number { code, phone } → { change_token, phone, phone_display, expires_in } (code sent to the new number)
        def number
          render json: { data: ::DriverApp::ChangeMobile.start(account: current_account, code: params.require(:code), phone: params.require(:phone),
                                                               ip: request.remote_ip) }
        end

        # POST /driver/mobile/resend { change_token } → the same answer, with a new code
        def resend
          render json: { data: ::DriverApp::ChangeMobile.resend(account: current_account, token: params.require(:change_token), ip: request.remote_ip) }
        end

        # PATCH /driver/mobile { change_token, code } → { phone, phone_display }
        def update
          account = ::DriverApp::ChangeMobile.finish(account: current_account, token: params.require(:change_token), code: params.require(:code))
          render json: { data: { phone: account.phone, phone_display: account.phone_display } }
        end
      end
    end
  end
end
