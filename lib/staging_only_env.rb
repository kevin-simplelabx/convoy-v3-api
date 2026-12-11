# Settings that only staging may use (test shortcuts: codes in responses, no code limits, sample data, mail filter,
# localhost CORS). A production host refuses to boot with any of them, so a copied staging env never reaches real
# customers. Staging says it is staging with APP_ENV=staging (config/deploy.staging.yml); every other production-mode
# host counts as production.
module StagingOnlyEnv
  KEYS = %w[MAIL_ONLY_TO APP_OTP_CODE PORTAL_SHOW_CODE DRIVER_SHOW_CODE STAFF_ACCESS_SHOW_LINK OTP_LIMITS_OFF SAMPLE_DATA
            CORS_ALLOW_LOCALHOST].freeze

  module_function

  # A real production host: production mode and not staging (db/seeds.rb loads only reference data there).
  def production_host?(env: ENV, production: Rails.env.production?) = production && env["APP_ENV"] != "staging"

  def check!(env: ENV, production: Rails.env.production?)
    return unless production_host?(env:, production:)

    set = KEYS.select { env[it].present? }
    raise "Staging-only settings in production: #{set.join(', ')} (remove them, or set APP_ENV=staging on staging)" if set.any?
  end
end
