# Refuse staging-only settings on a production host (lib/staging_only_env.rb).
Rails.application.config.after_initialize { StagingOnlyEnv.check! }
