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
    unless value.to_s.strip.start_with?("+") && Phonelib.parse(phone).valid?
      raise ApplicationService::Error.new("Enter a valid mobile number", details: { phone: [ "is not a valid mobile number" ] })
    end

    phone
  end

  # The region picked before log-in (SG, MY, TW, TH, HK); 422 otherwise.
  def country!(value)
    country = value.to_s.strip.upcase
    return country if DriverAccount::COUNTRIES.include?(country)

    raise ApplicationService::Error.new("Pick your region", details: { country: [ "is not one of #{DriverAccount::COUNTRIES.join(', ')}" ] })
  end

  # The sign-in device from request params (device_id, device_name, platform, country); 422 without a device id or region.
  def device!(params)
    id = params[:device_id].to_s.strip
    raise ApplicationService::Error.new("This phone has no device id", details: { device_id: [ "can't be blank" ] }) if id.blank?
    raise ApplicationService::Error.new("This phone has no device id", details: { device_id: [ "is too long" ] }) if id.size > 200

    platform = params[:platform].presence
    if platform && !DriverPhone.platforms.key?(platform)
      raise ApplicationService::Error.new("Unknown platform", details: { platform: [ "is not ios or android" ] })
    end

    Device.new(id:, name: params[:device_name].presence, platform:, country: country!(params[:country]))
  end
end
