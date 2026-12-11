# Private files. Production stores them in S3 (credentials s3.bucket / s3.region + aws.access_key_id /
# aws.secret_access_key, only in config/credentials/pro.yml.enc); everywhere else on local disk (storage/ in development
# and staging, tmp in test). Never a public URL: files are served through /api/v1/downloads/:token (DownloadsController).
s3 = Rails.application.credentials.s3
require "fog/aws" if s3.present?

CarrierWave.configure do |config|
  config.enable_processing = !Rails.env.test?
  config.cache_dir = Rails.root.join("tmp/uploads")

  if s3.present?
    config.storage = :fog
    config.fog_provider = "fog/aws"
    config.fog_credentials = {
      provider: "AWS",
      region: s3.fetch(:region),
      aws_access_key_id: Rails.application.credentials.dig(:aws, :access_key_id),
      aws_secret_access_key: Rails.application.credentials.dig(:aws, :secret_access_key)
    }
    config.fog_directory = s3.fetch(:bucket)
    config.fog_public = false
    config.fog_attributes = { "x-amz-server-side-encryption" => "AES256" }
  else
    config.storage = :file
    # One folder per parallel_tests process: record ids repeat across their databases.
    config.root = Rails.env.test? ? Rails.root.join("tmp/carrierwave#{ENV['TEST_ENV_NUMBER']}") : Rails.root.join("storage")
  end
end
