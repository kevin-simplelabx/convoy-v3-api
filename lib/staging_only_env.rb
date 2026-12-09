# Settings that only staging may use (test shortcuts that touch email). A production host refuses to boot with any of
# them, so a copied staging env never reaches real customers. Staging says it is staging with APP_ENV=staging
# (config/deploy.yml); every other production-mode host counts as production.
module StagingOnlyEnv
  KEYS = %w[MAIL_ONLY_TO APP_OTP_CODE].freeze

  module_function

  def check!(env: ENV, production: Rails.env.production?)
    return unless production && env["APP_ENV"] != "staging"

    set = KEYS.select { env[it].present? }
    raise "Staging-only settings in production: #{set.join(', ')} (remove them, or set APP_ENV=staging on staging)" if set.any?
  end
end
