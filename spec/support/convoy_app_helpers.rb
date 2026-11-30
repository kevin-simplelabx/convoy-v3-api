# Convoy App request specs: log a mobile / email in with the fixed code and send its token on a call.
module ConvoyAppHelpers
  APP_CODE = "123456".freeze
  APP_PASSWORD = "Convoy123".freeze

  def app_password = APP_PASSWORD

  # The phone fields every log-in sends.
  def app_phone(device_id: "spec-phone", name: "Pixel 8") = { device_id:, device_name: name, platform: "android" }

  # Token of the account that owns `mobile:` / `email:`. A mobile or personal email no account has signs up (Create Account
  # steps 1–2: profile_complete false); a work email uses the Work tab (logs in or creates); an existing personal email logs
  # in with `password:`. A new-phone code is answered too. Clears any other app's bearer so the example sends only what it
  # passes.
  def app_token(mobile: nil, email: nil, password: nil, device: "Pixel 8", device_id: "spec-phone")
    integration_session.bearer_token = nil
    phone = app_phone(device_id:, name: device)
    kind, value = mobile ? [ "mobile", mobile ] : [ "email", email ]
    identity = AppIdentity.find_by(kind:, value: ConvoyApp.normalize(kind, value))
    if kind == "email" && (identity ? identity.work? : !ConvoyApp.free_mail?(value.to_s.split("@").last.to_s.downcase))
      post work_code_api_v1_convoy_app_session_path, params: { email: }, as: :json
      post work_api_v1_convoy_app_session_path, params: { email:, code: APP_CODE, **phone }, as: :json
    elsif identity.nil?
      post code_api_v1_convoy_app_signup_path, params: { kind => value }, as: :json
      post api_v1_convoy_app_signup_path, params: { kind => value, code: APP_CODE, **phone }, as: :json
    elsif mobile
      post code_api_v1_convoy_app_session_path, params: { mobile: }, as: :json
      post api_v1_convoy_app_session_path, params: { mobile:, code: APP_CODE, **phone }, as: :json
    else
      post email_api_v1_convoy_app_session_path, params: { email:, password:, **phone }, as: :json
    end
    app_finish_new_device
    expect(response).to have_http_status(:ok), json.inspect
    json.dig(:data, :token)
  end

  # Answers the new-phone step with the fixed code when the last log-in asked for it.
  def app_finish_new_device
    return unless response.successful? && json.dig(:data, :next) == "new_device"

    post new_device_api_v1_convoy_app_session_path, params: { pending_token: json.dig(:data, :pending_token), code: APP_CODE }, as: :json
  end

  def app_as(token) = { "Authorization" => "Bearer #{token}" }

  # A signed-in account with Create Your Account done; returns [account, token].
  def app_user(mobile: "9188 2045", name: %w[Rachel Tan])
    token = app_token(mobile:)
    patch api_v1_convoy_app_profile_path, params: { profile: { first_name: name[0], last_name: name[1], accept_terms: true } },
                                           headers: app_as(token), as: :json
    expect(response).to have_http_status(:ok), json.inspect
    [ AppAccount.find(json.dig(:data, :id)), token ]
  end

  # Add Mobile / Email: both steps; the caller checks the response. extra: confirm_token, password (a valid one is sent by
  # default: the first personal email of an account sets it, anything else ignores it).
  def app_add_identity(token, kind:, value:, tag: "personal", replace: false, **extra)
    params = { kind:, value:, tag:, replace:, password: APP_PASSWORD, **extra }
    post code_api_v1_convoy_app_identities_path, params:, headers: app_as(token), as: :json
    return unless response.successful?

    post verify_api_v1_convoy_app_identities_path, params: params.merge(code: APP_CODE), headers: app_as(token), as: :json
  end

  # "Confirm it is you" for an identity with a code to it; returns the confirm token.
  def app_confirm(token, identity)
    post confirm_code_api_v1_convoy_app_identities_path, params: { identity_id: identity.id }, headers: app_as(token), as: :json
    post confirm_api_v1_convoy_app_identities_path, params: { identity_id: identity.id, code: APP_CODE }, headers: app_as(token), as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json.dig(:data, :confirm_token)
  end

  # Change Mobile / Change Personal Email: Confirm it is you, then both steps with replace.
  def app_change_identity(token, account, kind:, value:)
    old = account.reload.identities.find { it.kind == kind && it.personal? }
    app_add_identity(token, kind:, value:, replace: true, confirm_token: app_confirm(token, old))
  end
end

RSpec.configure { it.include ConvoyAppHelpers, type: :request }
