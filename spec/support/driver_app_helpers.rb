# Driver app request specs: sign a mobile in with the fixed code and send its token on a call. A number typed without "+"
# gets Singapore's +65 (the app always sends the dial code); every sign-in sends the region and a device id.
module DriverAppHelpers
  def driver_token(phone, device_id: "spec-phone-#{phone.delete('^0-9')}")
    integration_session.bearer_token = nil
    phone = "+65 #{phone}" unless phone.start_with?("+")
    post code_api_v1_driver_app_session_path, params: { phone:, country: "SG" }, as: :json
    post api_v1_driver_app_session_path, params: { phone:, code: "123456", country: "SG", device_id: }, as: :json
    json.dig(:data, :token)
  end

  def as(token) = { "Authorization" => "Bearer #{token}" }
end

RSpec.configure { it.include DriverAppHelpers, type: :request }
