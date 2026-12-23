# frozen_string_literal: true

# A user's authenticator app and backup codes, for two-step sign-in. It's set up
# once a code from the app was entered (enabled_at).
class TwoFactorCredential < ApplicationRecord
  ISSUER = 'Africa Ruby Community'
  CLOCK_DRIFT = 30 # seconds, before and after
  BACKUP_CODES = 10
  # Letters and digits that aren't mistaken for one another
  BACKUP_CODE_CHARACTERS = (('a'..'z').to_a + ('2'..'9').to_a - %w[i l o]).freeze
  MAX_FAILURES = 5
  BLOCKED_FOR = 15.minutes
  # An unfinished setup gets a new secret after this
  SETUP_VALID_FOR = 1.hour

  # Derived from secret_key_base, so there's no other key to manage. If that
  # changes, everyone sets up two-step sign-in again.
  def self.derived_key(purpose)
    Rails.application.key_generator.generate_key("two-factor #{purpose}", 32)
  end

  belongs_to :user, inverse_of: :two_factor_credential

  encrypts :otp_secret, key_provider: ActiveRecord::Encryption::KeyProvider.new(ActiveRecord::Encryption::Key.new(derived_key('secret')))

  before_validation -> { self.otp_secret ||= ROTP::Base32.random }

  # The user's credential, or an unfinished one to set up
  def self.for_setup(user)
    credential = user.two_factor_credential || user.create_two_factor_credential!
    credential.update!(otp_secret: ROTP::Base32.random) if !credential.enabled? && credential.updated_at < SETUP_VALID_FOR.ago
    credential
  end

  def enabled?
    enabled_at.present?
  end

  def blocked?
    blocked_until.present? && blocked_until.future?
  end

  # For the QR code
  def provisioning_uri
    totp.provisioning_uri(user.email)
  end

  # Turns it on with a first code from the app. Returns the backup codes, to
  # show once, or nil if the code is wrong.
  def enable!(code)
    with_lock do
      next if enabled? || !attempt { use_otp(code) }

      self.enabled_at = Time.current
      replace_backup_codes!
    end
  end

  # A code from the app, or a backup code. Each works once. Too many wrong
  # ones, and none are accepted for a while.
  def verify(code)
    with_lock { enabled? && attempt { use_otp(code) || use_backup_code(code) } }
  end

  # The old ones stop working. Returns the new ones, to show once.
  def replace_backup_codes!
    codes = Array.new(BACKUP_CODES) { SecureRandom.alphanumeric(10, chars: BACKUP_CODE_CHARACTERS) }
    update!(backup_codes: codes.map { |code| digest(code) })
    codes.map { |code| code.insert(5, '-') }
  end

  # What a session must hold to be past the second step. Changes if two-step
  # sign-in is set up again, so older sessions are asked for a code.
  def session_key
    "#{id}-#{enabled_at.to_i}"
  end

  # Never in JSON, such as the admin's
  def serializable_hash(options = nil)
    super.except('otp_secret', 'backup_codes')
  end

  private

  def totp
    ROTP::TOTP.new(otp_secret, issuer: ISSUER)
  end

  def attempt
    return false if blocked?

    if yield
      update!(failed_attempts: 0, blocked_until: nil)
    else
      failures = failed_attempts + 1
      blocked = failures >= MAX_FAILURES
      update!(failed_attempts: blocked ? 0 : failures, blocked_until: (BLOCKED_FOR.from_now if blocked))
      false
    end
  end

  def use_otp(code) # rubocop:disable Naming/PredicateMethod -- it also uses the code up
    code = normalize(code)
    return false unless code.match?(/\A\d{6}\z/)

    used_at = totp.verify(code, drift_behind: CLOCK_DRIFT, drift_ahead: CLOCK_DRIFT, after: last_otp_at)
    self.last_otp_at = used_at if used_at
    used_at.present?
  end

  def use_backup_code(code) # rubocop:disable Naming/PredicateMethod -- it also uses the code up
    used = digest(normalize(code))
    return false unless backup_codes.include?(used)

    self.backup_codes = backup_codes - [used]
    true
  end

  def normalize(code)
    code.to_s.downcase.gsub(/[\s-]/, '')
  end

  # The codes are long and random, so a keyed digest is enough
  def digest(code)
    OpenSSL::HMAC.hexdigest('SHA256', self.class.derived_key('backup codes'), code)
  end
end
