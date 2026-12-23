# frozen_string_literal: true

# Whether the signed-in user is past the second step in this session, however
# they signed in (password, GitHub, a link in an email). Kept with Devise's own
# session data, so it ends when they sign out.
class TwoFactorSession
  KEY = 'two_factor'

  def initialize(warden)
    @warden = warden
    @user = warden.user(:user)
  end

  def passed?
    return true if @user.nil?
    return !@user.two_factor_mandatory? unless @user.two_factor_enabled?

    @warden.session(:user)[KEY] == @user.two_factor_credential.session_key
  end

  def pass!
    @warden.session(:user)[KEY] = @user.two_factor_credential.session_key
  end
end
