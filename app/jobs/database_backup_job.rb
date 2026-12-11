class DatabaseBackupJob < ApplicationJob
  queue_as :default

  def perform = Backups::Database.call
end
