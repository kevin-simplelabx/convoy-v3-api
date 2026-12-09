# Convoy OS Forgot Password: emails a single-use link to set a new password (E8) when the email belongs to a user who
# may sign in. Answers the same either way, so the form never tells whether an email has an account.
module Auth
  class ForgotPassword < ApplicationService
    def initialize(email:)
      @email = email
    end

    def call
      user = User.find_for_authentication(email: @email)
      return unless user&.active_for_authentication?

      token = user.send(:set_reset_password_token)
      UserMailer.reset_password(user, token).deliver_later
    end
  end
end
