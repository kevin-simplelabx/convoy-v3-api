# == Schema Information
#
# Table name: file_access_logs
# Database name: primary
#
#  id            :bigint           not null, primary key
#  at            :timestamptz      not null
#  event         :string           default("open"), not null
#  version       :string
#  attachment_id :bigint
#  company_id    :bigint           not null
#  user_id       :bigint
#
# Indexes
#
#  index_file_access_logs_on_attachment_id      (attachment_id)
#  index_file_access_logs_on_company_id_and_at  (company_id,at)
#  index_file_access_logs_on_user_id            (user_id) WHERE (user_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (attachment_id => attachments.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# Who made a link to a sensitive Attachment (event `link`, V8-D1) or opened it (`open`, written by DownloadsController
# when the signed link is opened; the token carries the viewer), and when (V8-R7; D1 NRIC files). attachment_id is nullified when the file is removed; the log stays.
class FileAccessLog < ApplicationRecord
  include TenantScoped

  belongs_to :attachment, optional: true
  belongs_to :user, optional: true

  EVENTS = %w[link open].freeze

  validates :at, presence: true
  validates :event, inclusion: { in: EVENTS }
end
