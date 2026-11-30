# Text messages to Convoy App people. No SMS provider yet: each message is only logged (like the fixed one-time code);
# swap deliver for the provider's call when SMS goes out.
module ConvoyApp
  module Sms
    module_function

    # Change Mobile: the old number is told, in case it was not the person.
    def contact_changed(mobile, new_mobile)
      deliver(mobile, "Convoy: your account now uses #{new_mobile} instead of this number. If this was not you, log in with your email and change it back.")
    end

    def deliver(to, text) = Rails.logger.info("[sms] to=#{to} #{text}")
  end
end
