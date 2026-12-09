# Convoy OS Forgot Password (no sign-in): ask for the email link (E8), then set the new password with its token.
module Api
  module V1
    class PasswordsController < BaseController
      skip_before_action :authenticate!
      skip_after_action :verify_authorized

      # POST /api/v1/password/forgot { email } → 204 whether or not the email has an account.
      def forgot
        Auth::ForgotPassword.call(email: params.require(:email))
        head :no_content
      end

      # POST /api/v1/password/reset { token, password, password_confirmation } → 204; sign in again afterwards.
      def reset
        Auth::ResetPassword.call(token: params.require(:token), password: params.require(:password),
                                 password_confirmation: params[:password_confirmation])
        head :no_content
      end
    end
  end
end
