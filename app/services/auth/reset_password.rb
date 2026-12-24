# Set a New Password from the E8 link: the token works once and for Devise.reset_password_within. Signs the user out
# everywhere (every Bearer token), so a stolen sign-in stops working; they sign in again with the new password.
module Auth
  class ResetPassword < ApplicationService
    def initialize(token:, password:, password_confirmation:)
      @token = token
      @password = password
      @password_confirmation = password_confirmation
    end

    def call
      user = User.reset_password_by_token(reset_password_token: @token, password: @password, password_confirmation: @password_confirmation)
      raise Error.new("This link has expired or was already used. Go back to Forgot Password and ask for a new link", code: "link_expired", field: :token) if user.errors.include?(:reset_password_token)
      raise ActiveRecord::RecordInvalid, user if user.errors.any?

      user.allowlisted_jwts.destroy_all
      user
    end
  end
end
