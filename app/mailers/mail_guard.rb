# Staging sends real email (SendGrid) but the seeds hold addresses of real-looking domains (gmail.com, google.com,
# moe.edu.sg). With MAIL_ONLY_TO set (comma list of domains or full addresses, e.g. "simplelabx.io,convoy.sg"), mail to
# any other address is not sent, only logged. Unset (production) = no filter. Testers still get codes as dev_code.
class MailGuard
  def self.allowed = ENV["MAIL_ONLY_TO"].to_s.split(",").map { it.strip.downcase }.compact_blank

  def self.allowed?(address)
    list = allowed
    address = address.to_s.downcase
    list.empty? || list.any? { |a| a.include?("@") ? address == a : address.end_with?("@#{a}") }
  end

  def self.delivering_email(message)
    kept = Array(message.to).select { allowed?(it) }
    return if kept.size == Array(message.to).size

    Rails.logger.info("[MailGuard] not sent to #{(Array(message.to) - kept).join(', ')} (MAIL_ONLY_TO)")
    message.to = kept
    message.perform_deliveries = false if kept.empty?
  end
end
