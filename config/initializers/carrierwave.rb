# Files are stored on local disk for now (public/uploads in development, tmp in test).
# Switch to fog/S3 by setting config.storage and fog credentials in production.
CarrierWave.configure do |config|
  config.storage = :file
  config.enable_processing = !Rails.env.test?
  # One folder per parallel_tests process: record ids repeat across their databases.
  config.root = Rails.env.test? ? Rails.root.join("tmp/carrierwave#{ENV['TEST_ENV_NUMBER']}") : Rails.root.join("storage")
  config.cache_dir = Rails.root.join("tmp/uploads")
end
