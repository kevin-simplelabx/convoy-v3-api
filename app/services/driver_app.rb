# Convoy Driver app: sign-in by mobile number, the companies a driver works for, and (later phases) their runs.
module DriverApp
  # The phone a sign-in comes from: the app's own device id (kept on the phone), its name ("Pixel 8"), ios / android, and
  # the region picked before log-in.
  Device = Data.define(:id, :name, :platform, :country) do
    def to_h = { "i" => id, "n" => name, "p" => platform, "c" => country }
    def self.from_h(h) = new(id: h["i"], name: h["n"], platform: h["p"], country: h["c"])
  end

  module_function

  # The one-time code. No SMS provider yet, so it is always the same (DRIVER_OTP_CODE, default 123456) and nothing is
  # sent; swap this for a random code once SMS goes out.
  def otp_code = ENV["DRIVER_OTP_CODE"].presence || "123456"

  # Emailed codes are also returned as dev_code on dev / staging (DRIVER_SHOW_CODE=1). Never set it in production.
  def dev_code(code) = ENV["DRIVER_SHOW_CODE"] == "1" && code ? { dev_code: code } : {}

  # The mobile number typed with the region's dial code, in E.164. It must start with "+" (the app adds the region's
  # code); 422 otherwise or when it is not a mobile number.
  def phone!(value)
    phone = DriverAccount.normalize_value_for(:phone, value)
    raise ApplicationService::Error.new("Enter your mobile number", field_code: "required", field: :phone, details: { phone: [ "is not a valid mobile number" ] }) if value.to_s.strip.empty?
    unless value.to_s.strip.start_with?("+") && Phonelib.parse(phone).valid?
      raise ApplicationService::Error.new("#{value.to_s.strip} is not a valid mobile number. Check it and enter it again with your region's code, like +65 9123 4567",
                                          field: :phone, details: { phone: [ "is not a valid mobile number" ] })
    end

    phone
  end

  # Convoy suspended the account (Convoy Admin > Sign-ups): every sign-in is refused, 403 `suspended`. Checked only after
  # the driver proved the mobile, so the answer tells nothing to someone who only knows the number.
  def not_suspended!(account)
    return unless account.suspended?

    raise ApplicationService::Forbidden.new("Your Convoy Driver account is suspended. Contact Convoy for help", code: "suspended")
  end

  # The region picked before log-in or sign-up (a row of `regions`); 422 when unknown, 422 `region_closed` when Convoy
  # Admin has not opened it (Coming soon).
  def country!(value)
    region = Country.lookup(value)
    unless region
      raise ApplicationService::Error.new("Pick your region to continue", field_code: "not_in_list", field: :country, details: { country: [ "is not one of #{Country.codes.join(', ')}" ] })
    end
    unless region.open
      raise ApplicationService::Error.new("#{region.name} is not open yet. Pick another region", code: "region_closed", field: :country, details: { country: [ "is coming soon" ] })
    end

    region.code
  end

  # The sign-in device from request params (device_id, device_name, platform, country); 422 without a device id or region.
  def device!(params)
    id = params[:device_id].to_s.strip
    if id.blank?
      raise ApplicationService::Error.new("This phone has no device id. Close the app, open it again and try again", field_code: "required", field: :device_id,
                                          details: { device_id: [ "can't be blank" ] })
    end
    if id.size > 200
      raise ApplicationService::Error.new("This phone's device id is too long. Update the app and try again", field_code: "too_long", field: :device_id,
                                          details: { device_id: [ "is too long" ] })
    end

    platform = params[:platform].presence
    if platform && !DriverPhone.platforms.key?(platform)
      raise ApplicationService::Error.new("This phone says it is neither iOS nor Android. Update the app and try again", field_code: "not_in_list", field: :platform, details: { platform: [ "is not ios or android" ] })
    end

    Device.new(id:, name: params[:device_name].presence, platform:, country: country!(params[:country]))
  end
end
