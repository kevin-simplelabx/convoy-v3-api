# Convoy App (the consumer app: parents, shuttle staff, people who book buses): one account per person across every
# company, signed in with any mobile or email they verified.
module ConvoyApp
  # The phone a log-in comes from: the app's own device id (kept on the phone), its name and platform.
  Device = Data.define(:id, :name, :platform) do
    def to_h = { "i" => id, "n" => name, "p" => platform }
    def self.from_h(h) = new(id: h["i"], name: h["n"], platform: h["p"])
  end

  module_function

  # The Device of a log-in request (device_id required, 200 characters at most; platform ios / android or none).
  def device!(params)
    id = params[:device_id].to_s.strip
    raise ApplicationService::Error.new("This phone has no device id. Update the app and try again", field_code: "required", field: :device_id, details: { device_id: [ "can't be blank" ] }) if id.blank?
    raise ApplicationService::Error.new("This phone's device id is too long (200 characters at most)", field: :device_id, details: { device_id: [ "is too long" ] }) if id.size > 200

    platform = params[:platform].presence
    if platform && !AppPhone.platforms.key?(platform)
      raise ApplicationService::Error.new("Unknown platform. It must be ios or android", field_code: "not_in_list", field: :platform, details: { platform: [ "is not ios or android" ] })
    end

    Device.new(id:, name: params[:device_name].presence, platform:)
  end

  # Log In with something no account has (checked before any code or password is sent).
  def no_account!(display)
    raise ApplicationService::Error.new("No account with #{display} yet. Check for a typo, or create an account with it", code: "no_account", field: display.to_s.include?("@") ? :email : :mobile)
  end

  # "+65 **** 2045" / "r***n@gmail.com": where a code went when the person has not proved who they are yet.
  def masked(identity)
    return masked_mobile(identity.value) if identity.mobile?

    name, domain = identity.value.split("@", 2)
    "#{name[0]}***#{name[-1] if name.size > 1}@#{domain}"
  end

  # "+65 **** 2045"; other countries "+886 **** 678": the country code and the last digits only.
  def masked_mobile(value)
    return "+65 **** #{value.last(4)}" if value.start_with?("+65")

    "+#{Phonelib.parse(value).country_code} **** #{value.last(3)}"
  end

  # Personal mail providers: never a work email (Mobile and Emails › Add Work Email).
  FREE_MAIL = %w[gmail.com googlemail.com hotmail.com outlook.com live.com msn.com yahoo.com yahoo.com.sg ymail.com icloud.com me.com
                 mac.com aol.com proton.me protonmail.com qq.com 163.com 126.com singnet.com.sg zoho.com gmx.com mail.com yandex.com].freeze

  # The one-time code sent to a mobile. No SMS provider yet, so it is always the same (APP_OTP_CODE, default 123456) and
  # nothing is sent; swap this for a random code once SMS goes out.
  def otp_code = ENV["APP_OTP_CODE"].presence || "123456"

  # The one-time code sent to an email (AppMailer.code): random in production; APP_OTP_CODE fixes it (staging only, so
  # testers sign in with seeded addresses MailGuard does not mail; refused in production by the boot check).
  # Development and test use otp_code.
  def email_code
    return otp_code if ENV["APP_OTP_CODE"].present? || !Rails.env.production?

    format("%06d", SecureRandom.random_number(1_000_000))
  end

  def free_mail?(domain) = FREE_MAIL.include?(domain.to_s.downcase)

  # "+6591882045" or "rachel@x.com" from what was typed; kind :mobile / :email.
  def normalize(kind, value)
    kind.to_s == "mobile" ? AppIdentity.normalize_mobile(value) : value.to_s.strip.downcase
  end
end
