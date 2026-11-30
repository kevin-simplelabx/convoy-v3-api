# The biometric log-in key of a phone (Driver app DriverPhone, Convoy App AppPhone): the phone keeps an ECDSA P-256
# private key unlocked by Face ID / fingerprint; the row keeps the public key (DER SubjectPublicKeyInfo, Base64) and one
# server challenge at a time (2 minutes, used once). The phone signs the challenge with SHA-256 (DER signature, Base64).
# Columns: biometric_public_key, biometric_enabled_at, challenge_digest, challenge_expires_at.
module BiometricKey
  extend ActiveSupport::Concern

  CHALLENGE_TTL = 2.minutes

  included do
    scope :with_biometric, -> { where.not(biometric_public_key: nil) }
  end

  class_methods do
    # The EC P-256 key from Base64 DER (or PEM), else nil.
    def public_key(text)
      raw = text.to_s.include?("BEGIN") ? text.to_s : Base64.decode64(text.to_s)
      key = OpenSSL::PKey.read(raw)
      key if key.is_a?(OpenSSL::PKey::EC) && key.group.curve_name == "prime256v1" && !key.private?
    rescue OpenSSL::PKey::PKeyError, ArgumentError
      nil
    end
  end

  def biometric? = biometric_public_key.present?

  def biometric_on!(public_key)
    update!(biometric_public_key: public_key.to_s.strip, biometric_enabled_at: Time.current, challenge_digest: nil, challenge_expires_at: nil)
  end

  def biometric_off!
    update!(biometric_public_key: nil, biometric_enabled_at: nil, challenge_digest: nil, challenge_expires_at: nil)
  end

  # A new challenge (the older one stops working). Returns the plain challenge.
  def challenge!
    challenge = SecureRandom.urlsafe_base64(32)
    update!(challenge_digest: Digest::SHA256.hexdigest(challenge), challenge_expires_at: CHALLENGE_TTL.from_now)
    challenge
  end

  # True when the challenge is this phone's current one and the signature over it verifies with the saved key. The
  # challenge is used up either way.
  def signed?(challenge, signature)
    return false unless biometric? && challenge_digest && challenge_expires_at&.future?

    current = ActiveSupport::SecurityUtils.secure_compare(challenge_digest, Digest::SHA256.hexdigest(challenge.to_s))
    update!(challenge_digest: nil, challenge_expires_at: nil)
    current && self.class.public_key(biometric_public_key).verify("SHA256", Base64.decode64(signature.to_s), challenge.to_s)
  rescue OpenSSL::PKey::PKeyError, ArgumentError
    false
  end
end
