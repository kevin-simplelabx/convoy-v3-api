# Signed, expiring tokens for private files: { gid, mount, version, company } verified by DownloadsController.
# The link alone opens the file (an <img src> cannot send the Bearer header), like a pre-signed URL.
# A file kept as an Attachment (HasAttachments has_attachment) is linked through its Attachment; a sensitive one also
# carries the viewer (Current.user), lasts 5 minutes, and opening it writes a FileAccessLog (log_open). A file its owner
# hides (Attachment#openable?, e.g. NRIC with the company switch off) does not open.
module Download
  PURPOSE = :download
  TTL = 1.hour
  # A sensitive file (V8-D1 NRIC): its link lasts 5 minutes.
  SENSITIVE_TTL = 5.minutes

  def self.ttl_for(record) = record.is_a?(Attachment) && record.sensitive? ? SENSITIVE_TTL : TTL

  def self.token_for(record, mount, version = nil)
    if (attachment = record.try(:attachment_for, mount))
      record, mount = attachment, :file
    end
    data = { "gid" => record.to_global_id.to_s, "mount" => mount.to_s, "version" => version&.to_s, "company" => ActsAsTenant.current_tenant&.id }
    data["viewer"] = Current.user&.id if record.is_a?(Attachment) && record.sensitive?
    verifier.generate(data, expires_in: ttl_for(record), purpose: PURPOSE)
  end

  # Returns the uploader (or its version) for a token, or nil when the token is bad, expired or the record is gone.
  # Tokens are only issued when a record is rendered to a user allowed to see it; tenant models are looked up
  # inside the company the token was issued in, so a token cannot open another company's file.
  def self.resolve(token)
    data = verifier.verified(token, purpose: PURPOSE) or return nil
    record = locate(data["gid"], data["company"]) or return nil
    uploader = record.public_send(data["mount"])
    data["version"] ? uploader.versions[data["version"].to_sym] : uploader
  rescue ActiveRecord::RecordNotFound, ActsAsTenant::Errors::NoTenantSet, NoMethodError
    nil
  end

  # Writes who opened a sensitive Attachment, when its token says so (see token_for).
  def self.log_open(token)
    data = verifier.verified(token, purpose: PURPOSE) or return
    return unless data.key?("viewer")

    company = Company.find_by(id: data["company"]) or return
    ActsAsTenant.with_tenant(company) do
      attachment = GlobalID::Locator.locate(data["gid"]) or return
      FileAccessLog.create!(attachment:, user_id: data["viewer"], version: data["version"], event: "open", at: Time.current)
    end
  end

  def self.locate(gid, company_id)
    company = company_id && Company.find_by(id: company_id)
    return GlobalID::Locator.locate(gid) unless company

    ActsAsTenant.with_tenant(company) do
      record = GlobalID::Locator.locate(gid)
      record unless record.is_a?(Attachment) && !record.openable?
    end
  end

  def self.verifier
    Rails.application.message_verifier(:downloads)
  end
end
